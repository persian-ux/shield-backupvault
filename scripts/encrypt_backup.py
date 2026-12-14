import os
import sys
import secrets
from pathlib import Path
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

BASE_DIR = Path(__file__).resolve().parent.parent
KEY_FILE = BASE_DIR / "secrets" / "backup.key"
OUTPUT_DIR = BASE_DIR / "staging" / "encrypted"

ALLOWED_EXTENSIONS = (".sql", ".tar.gz")


def encrypt_backup(file_path):
    if not KEY_FILE.is_file():
        raise FileNotFoundError("Encryption key not found")

    if not file_path.is_file():
        raise FileNotFoundError(f"Backup file not found: {file_path}")

    if not file_path.name.endswith(ALLOWED_EXTENSIONS):
        raise ValueError("Only .sql and .tar.gz files are supported")

    key = KEY_FILE.read_bytes()

    if len(key) != 32:
        raise ValueError("Invalid AES-256 key length")

    plaintext = file_path.read_bytes()

    if not plaintext:
        raise ValueError("Backup file is empty")

    nonce = secrets.token_bytes(12)
    ciphertext = AESGCM(key).encrypt(nonce, plaintext, None)

    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

    output_file = OUTPUT_DIR / (file_path.name + ".enc")

    with output_file.open("xb") as encrypted:
        encrypted.write(nonce + ciphertext)

    os.chmod(output_file, 0o600)

    print(f"Encrypted: {file_path.name}")
    print(f"Saved: {output_file}")
    print(f"Size: {output_file.stat().st_size} bytes")

    return output_file


if __name__ == "__main__":
    if len(sys.argv) != 2:
        print("Usage: python encrypt_backup.py <backup.sql|backup.tar.gz>")
        sys.exit(1)

    try:
        encrypt_backup(Path(sys.argv[1]).resolve())
    except Exception as error:
        print(f"Encryption failed: {error}")
        sys.exit(1)
