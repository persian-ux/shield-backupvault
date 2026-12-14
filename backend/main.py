
from datetime import datetime, timezone
from pathlib import Path
from threading import Lock, Thread
import subprocess
import uuid

from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware

# Project paths
BASE_DIR = Path(__file__).resolve().parent.parent
BACKUP_SCRIPT = BASE_DIR / "scripts" / "backup_pipeline.sh"

app = FastAPI(
    title="Shield BackupVault API",
    description="Backend API for backup infrastructure management",
    version="1.0.0",
)

# Allow requests from the local React development server only.
app.add_middleware(
    CORSMiddleware,
    allow_origins=["http://localhost:5173"],
    allow_credentials=False,
    allow_methods=["GET", "POST"],
    allow_headers=["Content-Type"],
)

lock = Lock()

STAGES = [
    "Database Backup",
    "AES-256 Encryption",
    "MinIO Upload",
    "Upload Verification",
    "Website Backup",
    "Retention Cleanup",
]

state = {
    "running": False,
    "status": "idle",
    "run_id": None,
    "started_at": None,
    "finished_at": None,
    "return_code": None,
    "current_stage": 0,
    "stage_name": "Waiting to start",
    "progress": 0,
    "logs": [],
}


def add_log(message: str):
    with lock:
        state["logs"].append(message)
        state["logs"] = state["logs"][-300:]


def monitor_backup(process: subprocess.Popen):
    try:
        if process.stdout is not None:
            for line in process.stdout:
                line = line.rstrip()
                if not line:
                    continue

                add_log(line)

                # Detect pipeline stages from script output.
                for index, stage in enumerate(STAGES, start=1):
                    if f"[{index}/6]" in line:
                        with lock:
                            state["current_stage"] = index
                            state["stage_name"] = stage
                            state["progress"] = round(
                                ((index - 1) / 6) * 100
                            )
                        break

        return_code = process.wait()

        with lock:
            state["running"] = False
            state["return_code"] = return_code
            state["finished_at"] = datetime.now(
                timezone.utc
            ).isoformat()

            if return_code == 0:
                state["status"] = "completed"
                state["current_stage"] = 6
                state["stage_name"] = "Backup completed"
                state["progress"] = 100
            else:
                state["status"] = "failed"
                state["stage_name"] = "Backup failed"

        add_log(
            "BACKUP PROCESS FINISHED "
            f"with exit code {return_code}"
        )

    except Exception as error:
        with lock:
            state["running"] = False
            state["status"] = "failed"
            state["stage_name"] = "Backend monitoring error"

        add_log(f"Backend error: {error}")


@app.get("/")
def root():
    return {
        "message": "Shield BackupVault API is running",
        "version": "1.0.0",
    }


@app.get("/api/status")
def get_status():
    with lock:
        return {
            key: value
            for key, value in state.items()
            if key != "logs"
        }


@app.get("/api/logs")
def get_logs():
    with lock:
        return {"logs": list(state["logs"])}


@app.post("/api/backup/start")
def start_backup():
    with lock:
        if state["running"]:
            raise HTTPException(
                status_code=409,
                detail="A backup is already running.",
            )

        if not BACKUP_SCRIPT.is_file():
            raise HTTPException(
                status_code=500,
                detail="Backup script was not found.",
            )

        try:
            process = subprocess.Popen(
                ["/bin/bash", str(BACKUP_SCRIPT)],
                cwd=str(BASE_DIR),
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                bufsize=1,
            )
        except OSError as error:
            raise HTTPException(
                status_code=500,
                detail=f"Could not start backup: {error}",
            )

        state.update({
            "running": True,
            "status": "running",
            "run_id": str(uuid.uuid4()),
            "started_at": datetime.now(
                timezone.utc
            ).isoformat(),
            "finished_at": None,
            "return_code": None,
            "current_stage": 0,
            "stage_name": "Starting backup",
            "progress": 0,
            "logs": ["Backup process started."],
        })

    Thread(
        target=monitor_backup,
        args=(process,),
        daemon=True,
    ).start()

    return {
        "message": "Backup started successfully.",
        "run_id": state["run_id"],
        "status": "running",
    }
