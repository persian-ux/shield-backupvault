import { useEffect, useState } from "react";
import {
  ShieldCheck, LayoutDashboard, Database, HardDrive,
  Activity, FileText, Settings, Play, RefreshCw,
  Clock, CheckCircle2, Server, Cloud,
  ArrowUpRight, LockKeyhole, CalendarClock,
  AlertCircle
} from "lucide-react";
import "./App.css";

const API = "http://127.0.0.1:8000";

const workflow = [
  "Database Backup",
  "AES-256 Encryption",
  "MinIO Upload",
  "Upload Verification",
  "Website Backup",
  "Retention Cleanup",
];

function App() {
  const [active, setActive] = useState("Overview");
  const [running, setRunning] = useState(false);
  const [error, setError] = useState("");
  const [connected, setConnected] = useState(false);

  const [backupStatus, setBackupStatus] = useState({
    running: false,
    status: "idle",
    current_stage: 0,
    stage_name: "Waiting to start",
    progress: 0,
  });

  // Retrieve real backup status from FastAPI
  useEffect(() => {
    let mounted = true;

    const fetchStatus = async () => {
      try {
        const response = await fetch(`${API}/api/status`);

        if (!response.ok) {
          throw new Error("Could not retrieve backup status");
        }

        const data = await response.json();

        if (mounted) {
          setBackupStatus(data);
          setRunning(data.running);
          setConnected(true);
          setError("");
        }
      } catch {
        if (mounted) {
          setConnected(false);
          setError("Backend connection unavailable. Check FastAPI.");
        }
      }
    };

    fetchStatus();

    const interval = setInterval(fetchStatus, 1500);

    return () => {
      mounted = false;
      clearInterval(interval);
    };
  }, []);

  // Start the actual backup pipeline
  const startBackup = async () => {
    setError("");

    try {
      const response = await fetch(`${API}/api/backup/start`, {
        method: "POST",
      });

      const data = await response.json();

      if (!response.ok) {
        throw new Error(data.detail || "Backup could not start");
      }

      setRunning(true);
    } catch (err) {
      setError(err.message);
    }
  };

  const nav = [
    { name: "Overview", icon: LayoutDashboard },
    { name: "Backups", icon: Database },
    { name: "Storage", icon: HardDrive },
    { name: "Restore", icon: RefreshCw },
    { name: "Health Monitor", icon: Activity },
    { name: "Activity Logs", icon: FileText },
    { name: "Cron Schedule", icon: CalendarClock },
  ];

  return (
    <div className="app-shell">
      <aside className="sidebar">
        <div className="brand">
          <div className="brand-icon">
            <ShieldCheck size={25} />
          </div>
          <div>
            <h2>Shield<span>Vault</span></h2>
            <small>BACKUP INFRASTRUCTURE</small>
          </div>
        </div>

        <div className="nav-label">WORKSPACE</div>

        <nav>
          {nav.map((item) => {
            const Icon = item.icon;

            return (
              <button
                key={item.name}
                className={`nav-item ${active === item.name ? "selected" : ""}`}
                onClick={() => setActive(item.name)}
              >
                <Icon size={18} />
                <span>{item.name}</span>
              </button>
            );
          })}
        </nav>

        <div className="sidebar-bottom">
          <div className="security-card">
            <LockKeyhole size={19} />
            <strong>Secure Storage</strong>
            <p>AES-256-GCM encryption enabled</p>
            <span><i /> Encryption active</span>
          </div>

          <div className="profile">
            <div className="avatar">SV</div>
            <div>
              <strong>System Admin</strong>
              <small>Administrator</small>
            </div>
            <Settings size={17} />
          </div>
        </div>
      </aside>

      <main className="main-content">
        <header className="topbar">
          <div>
            <div className="breadcrumb">
              Workspace / <span>{active}</span>
            </div>
            <h1>{active}</h1>
          </div>

          <div className="top-actions">
            <div className="live-status">
              <i />
              {connected ? "API Connected" : "API Offline"}
            </div>
            <div className="date-label">
              <Clock size={15} /> Backup Infrastructure
            </div>
          </div>
        </header>

        <section className="welcome-row">
          <div>
            <h2>Backup Infrastructure Overview</h2>
            <p>Monitor, protect, and recover your critical infrastructure.</p>
          </div>

          <button
            className="primary-button"
            disabled={running || !connected}
            onClick={startBackup}
          >
            <Play size={17} fill="currentColor" />
            {running ? "Backup Running..." : "Run Full Backup"}
          </button>
        </section>

        {error && (
          <div className="storage-note">
            <AlertCircle size={16} />
            {error}
          </div>
        )}

        <section className="stats-grid">
          <StatCard
            icon={Database}
            label="Database"
            value="MySQL 8.4"
            detail="shield_demo"
            status="Configured"
          />

          <StatCard
            icon={Cloud}
            label="Object Storage"
            value="MinIO"
            detail="shield-backups"
            status="Configured"
          />

          <StatCard
            icon={LockKeyhole}
            label="Encryption"
            value="AES-256-GCM"
            detail="32-byte key"
            status="Enabled"
          />

          <StatCard
            icon={Server}
            label="Infrastructure"
            value="Ubuntu Server"
            detail="VMware Virtual Machine"
            status="Online"
          />
        </section>

        <div className="content-grid">
          <section className="panel workflow-panel">
            <div className="panel-heading">
              <div>
                <h3>Backup Workflow</h3>
                <p>Automated backup execution pipeline</p>
              </div>
              <span className="neutral-tag">6 STAGES</span>
            </div>

            <div className="workflow-list">
              {workflow.map((step, index) => {
                const completed =
                  backupStatus.status === "completed" ||
                  (
                    backupStatus.current_stage > index + 1 &&
                    backupStatus.status !== "failed"
                  );

                const current =
                  backupStatus.running &&
                  backupStatus.current_stage === index + 1;

                const failed =
                  backupStatus.status === "failed" &&
                  backupStatus.current_stage === index + 1;

                return (
                  <div className="workflow-step" key={step}>
                    <div className="step-number">
                      {String(index + 1).padStart(2, "0")}
                    </div>

                    <div className="step-info">
                      <strong>{step}</strong>
                      <small>
                        {completed
                          ? "Completed successfully"
                          : current
                            ? "Executing..."
                            : failed
                              ? "Execution failed"
                              : "Waiting for execution"}
                      </small>
                    </div>

                    <span
                      className={
                        completed
                          ? "enabled-tag"
                          : "waiting-tag"
                      }
                    >
                      {completed
                        ? "Completed"
                        : current
                          ? "Running"
                          : failed
                            ? "Failed"
                            : "Pending"}
                    </span>
                  </div>
                );
              })}
            </div>

            <div className="progress-footer">
              <div>
                <span>Pipeline progress</span>
                <strong>{backupStatus.progress}%</strong>
              </div>

              <div className="progress-track">
                <div
                  style={{
                    width: `${backupStatus.progress}%`,
                  }}
                />
              </div>

              <p>
                Current stage: {backupStatus.stage_name}
              </p>
            </div>
          </section>

          <section className="right-column">
            <div className="panel health-panel">
              <div className="panel-heading">
                <div>
                  <h3>System Health</h3>
                  <p>Infrastructure components</p>
                </div>
                <Activity size={19} className="muted-icon" />
              </div>

              {[
                "MySQL Database",
                "MinIO Object Storage",
                "Cron Scheduler",
                "Encryption Key",
              ].map((name) => (
                <div className="health-row" key={name}>
                  <span><i /> {name}</span>
                  <strong>Configured</strong>
                </div>
              ))}

              <div className="health-footer">
                <CheckCircle2 size={16} />
                Health status requires live verification
              </div>
            </div>

            <div className="panel schedule-panel">
              <div className="panel-heading">
                <div>
                  <h3>Scheduled Tasks</h3>
                  <p>Current Cron configuration</p>
                </div>
                <CalendarClock size={19} className="muted-icon" />
              </div>

              <div className="schedule-item">
                <div className="schedule-icon">
                  <Database size={18} />
                </div>
                <div>
                  <strong>Full Backup</strong>
                  <small>Daily at 02:00 AM</small>
                </div>
                <span className="enabled-tag">Enabled</span>
              </div>

              <div className="schedule-item">
                <div className="schedule-icon">
                  <Activity size={18} />
                </div>
                <div>
                  <strong>Health Check</strong>
                  <small>Every 6 hours</small>
                </div>
                <span className="enabled-tag">Enabled</span>
              </div>
            </div>
          </section>
        </div>

        <section className="panel storage-panel">
          <div className="panel-heading">
            <div>
              <h3>Object Storage</h3>
              <p>MinIO backup bucket overview</p>
            </div>

            <button
              className="text-button"
              onClick={() => setActive("Storage")}
            >
              View Storage <ArrowUpRight size={15} />
            </button>
          </div>

          <div className="storage-content">
            <div className="storage-icon">
              <HardDrive size={23} />
            </div>

            <div>
              <strong>shield-backups</strong>
              <small>MinIO · local object storage</small>
            </div>

            <span className="neutral-tag">Bucket configured</span>
          </div>

          <div className="storage-note">
            <AlertCircle size={15} />
            Live backup inventory will be added in the next integration stage.
          </div>
        </section>

        <footer className="footer">
          <span>
            <ShieldCheck size={15} /> Shield BackupVault
          </span>
          <span>
            Secure Backup Infrastructure · Dashboard
          </span>
        </footer>
      </main>
    </div>
  );
}

function StatCard({ icon: Icon, label, value, detail, status }) {
  return (
    <div className="panel stat-card">
      <div className="stat-top">
        <span>{label}</span>
        <div className="stat-icon">
          <Icon size={19} />
        </div>
      </div>

      <h2>{value}</h2>
      <p>{detail}</p>

      <div className="stat-status">
        <i /> {status}
      </div>
    </div>
  );
}

export default App;
