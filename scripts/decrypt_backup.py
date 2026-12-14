import os
import sys
from pathlib import Path
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

BASE_DIR = Path(__file__).resolve().parent.parent

KEY_FILE = BASE_DIR / "secrets" / "backup.key"
ENCRYPTED_DIR = BASE_DIR / "staging" / "encrypted"
RESTORE_DIR = BASE_DIR / "staging" / "restored"


def decrypt_backup(filename):
    if Path(filename).name != filename:
        raise ValueError("Invalid backup filename")

    if not filename.endswith((".sql.enc", ".tar.gz.enc")):
        raise ValueError("Only .sql.enc and .tar.gz.enc files are supported")

    if not KEY_FILE.is_file():
        raise FileNotFoundError("Encryption key not found")

    encrypted_file = ENCRYPTED_DIR / filename

    if not encrypted_file.is_file():
        raise FileNotFoundError(f"Encrypted backup not found: {filename}")

    key = KEY_FILE.read_bytes()

    if len(key) != 32:
        raise ValueError("Invalid AES-256 key length")

    encrypted_data = encrypted_file.read_bytes()

    if len(encrypted_data) < 13:
        raise ValueError("Encrypted backup is too small or corrupted")

    nonce = encrypted_data[:12]
    ciphertext = encrypted_data[12:]

    # AES-GCM authenticates the encrypted data during decryption.
    plaintext = AESGCM(key).decrypt(nonce, ciphertext, None)

    if not plaintext:
        raise ValueError("Decrypted backup is empty")

    RESTORE_DIR.mkdir(parents=True, exist_ok=True)

    output_file = RESTORE_DIR / filename[:-4]

    # Never overwrite an existing restored file.
    with output_file.open("xb") as restored:
        restored.write(plaintext)

    os.chmod(output_file, 0o600)

    print("Decryption successful!")
    print(f"Restored file: {output_file}")
    print(f"Size: {output_file.stat().st_size} bytes")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        print("Usage: python decrypt_backup.py <backup.sql.enc|backup.tar.gz.enc>")
        sys.exit(1)

    try:
        decrypt_backup(sys.argv[1])
    except Exception as error:
        print(f"Decryption failed: {error}")
        sys.exit(1)
