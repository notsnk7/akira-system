#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

echo "[1/4] Validando sintaxe Bash..."
bash -n "${REPO_ROOT}/lib/akira_common.sh"
bash -n "${REPO_ROOT}/setup.sh"
bash -n "${REPO_ROOT}/start.sh"
bash -n "${REPO_ROOT}/atualizar.sh"
echo "  OK"

echo "[2/4] Testando instalação não interativa, permissão 600/700 da credencial e preservação de Banco/..."
python3 - "$REPO_ROOT" << 'PY'
import hashlib, http.server, json, os, shutil, stat, subprocess, tempfile, threading
from pathlib import Path

repo_root = Path(sys.argv[1]) if False else Path(os.sys.argv[1])

fake_elf = b"\x7fELF" + b"\x00" * 1020
fake_sha = hashlib.sha256(fake_elf).hexdigest()
fake_bytes = len(fake_elf)
fake_token = "a" * 64
test_key = "AKIRA-TEST-KEY-1234567890-ABCDEFGH"
corrupt_mode = {"bad_sha": False, "status_ativar": 200}

class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass
    def do_GET(self):
        if self.path == "/readyz":
            self._json(200, {"ok": True})
        elif self.path == "/v1/manifesto":
            origin = f"http://127.0.0.1:{self.server.server_port}"
            self._json(200, {
                "versao": "0.9-beta",
                "build": "0.9.0-beta.1",
                "origem": origin,
                "arquivos": {
                    "x86_64": {"bytes": fake_bytes, "sha256": fake_sha},
                    "aarch64": {"bytes": fake_bytes, "sha256": fake_sha},
                }
            })
        else:
            self._json(404, {"ok": False})
    def do_POST(self):
        length = int(self.headers.get("Content-Length", "0"))
        body = json.loads(self.rfile.read(length).decode("utf-8"))
        if self.path == "/v1/ativar":
            assert set(body.keys()) == {"key", "install_id", "arch"}, f"keys inesperadas: {body.keys()}"
            if corrupt_mode["status_ativar"] != 200:
                self._json(corrupt_mode["status_ativar"], {"ok": False, "error": "revoked"})
                return
            self._json(200, {"ok": True, "token": fake_token})
        elif self.path == "/v1/baixar":
            assert set(body.keys()) == {"token", "install_id", "arch"}, f"keys inesperadas: {body.keys()}"
            data = (b"\x7fELF" + b"\x01" * 1020) if corrupt_mode["bad_sha"] else fake_elf
            self.send_response(200)
            self.send_header("Content-Type", "application/octet-stream")
            self.send_header("Content-Length", str(len(data)))
            self.send_header("X-Akira-Sha256", fake_sha)
            self.end_headers()
            self.wfile.write(data)
        else:
            self._json(404, {"ok": False})
    def _json(self, code, obj):
        raw = json.dumps(obj).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
port = server.server_port
origin = f"http://127.0.0.1:{port}"
t = threading.Thread(target=server.serve_forever, daemon=True)
t.start()

try:
    with tempfile.TemporaryDirectory(prefix="akira-client-test-") as td:
        tmp = Path(td)
        for rel in ["setup.sh", "start.sh", "atualizar.sh", "config.json.template", "lib/akira_common.sh", "Banco/textos_gold.json"]:
            dst = tmp / rel
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(repo_root / rel, dst)
        # Escreve release.json de teste com o hash do fake_elf
        (tmp / "release.json").write_text(json.dumps({
            "versao": "0.9-beta",
            "build": "0.9.0-beta.1",
            "arquivos": {
                "x86_64": {"bytes": fake_bytes, "sha256": fake_sha},
                "aarch64": {"bytes": fake_bytes, "sha256": fake_sha},
            }
        }), encoding="utf-8")
        # Marca Banco/ existente para provar que nunca é sobrescrito
        custom_marker = tmp / "Banco" / "bot.db"
        custom_marker.write_bytes(b"SQLITE_EXISTENTE_PRESERVAR")

        env = os.environ.copy()
        env.update({
            "AKIRA_ALLOW_LOOPBACK_TEST": "1",
            "AKIRA_TEST_ORIGIN": origin,
            "AKIRA_SEM_INTERACAO": "1",
            "AKIRA_KEY": test_key,
            "AKIRA_NOME_BOT": "Akira Teste",
            "AKIRA_NICK_DONO": "Tester",
            "AKIRA_NUMERO_DONO": "5511999999999",
            "AKIRA_PREFIXO": "!",
            "AKIRA_CONEXAO": "qr",
            "AKIRA_FUSO_UTC": "-3",
            "AKIRA_SCRIPTS_NOVOS": "1",
        })

        res = subprocess.run(["bash", str(tmp / "setup.sh")], cwd=tmp, env=env, capture_output=True, text=True)
        assert res.returncode == 0, f"setup.sh falhou:\n{res.stdout}\n{res.stderr}"

        # Verifica permissões 700 / 600 e ausência da chave de compra
        cred_dir = tmp / ".akira"
        cred_file = cred_dir / "credencial.json"
        assert stat.S_IMODE(cred_dir.stat().st_mode) == 0o700, f"dir mode != 700: {oct(cred_dir.stat().st_mode)}"
        assert stat.S_IMODE(cred_file.stat().st_mode) == 0o600, f"file mode != 600: {oct(cred_file.stat().st_mode)}"
        cred_raw = cred_file.read_text(encoding="utf-8")
        assert test_key not in cred_raw, "chave de compra vazou em credencial.json!"
        cred = json.loads(cred_raw)
        assert set(cred.keys()) == {"install_id", "token", "origem"}
        assert cred["token"] == fake_token
        assert cred["origem"] == origin

        # Verifica config.json gerado e Banco/ intacto
        cfg = json.loads((tmp / "config.json").read_text(encoding="utf-8"))
        assert cfg["nome_bot"] == "Akira Teste"
        assert cfg["prefixo"] == "!"
        assert cfg["pasta_dados"] == "Banco"
        assert custom_marker.read_bytes() == b"SQLITE_EXISTENTE_PRESERVAR"
        print("  OK (setup + credencial 700/600 + Banco preservado)")

        print("[3/4] Testando rejeição de SHA-256 divergente no atualizar.sh...")
        bin_path = tmp / "bin" / "akira-system"
        before_bin = bin_path.read_bytes()
        corrupt_mode["bad_sha"] = True
        upd_fail = subprocess.run(["bash", str(tmp / "atualizar.sh")], cwd=tmp, env=env, capture_output=True, text=True)
        assert upd_fail.returncode != 0, "atualizar.sh deveria falhar com SHA-256 divergente!"
        assert bin_path.read_bytes() == before_bin, "binário existente não deveria ter sido substituído!"
        print("  OK (SHA-256 divergente bloqueado sem tocar no binário)")

        print("[4/4] Testando atualização válida com preservação de dados...")
        corrupt_mode["bad_sha"] = False
        upd_ok = subprocess.run(["bash", str(tmp / "atualizar.sh")], cwd=tmp, env=env, capture_output=True, text=True)
        assert upd_ok.returncode == 0, f"atualizar.sh falhou:\n{upd_ok.stdout}\n{upd_ok.stderr}"
        assert (tmp / "bin" / "akira-system.prev").exists(), "backup .prev deveria existir"
        assert custom_marker.read_bytes() == b"SQLITE_EXISTENTE_PRESERVAR"
        assert json.loads((tmp / "config.json").read_text(encoding="utf-8"))["prefixo"] == "!"
        print("  OK (atualizar.sh + backup .prev + dados preservados)")
finally:
    server.shutdown()
PY

echo "Todos os testes do cliente passaram!"
