#!/usr/bin/env bash
set -euo pipefail
umask 077

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# shellcheck source=lib/akira_common.sh
source "${SCRIPT_DIR}/lib/akira_common.sh"

akira_require_runtime_deps

ORIGIN="$(akira_resolve_origin)"
ARCH="$(akira_detect_arch)"
RELEASE_FILE="${SCRIPT_DIR}/release.json"
CRED_FILE="${SCRIPT_DIR}/.akira/credencial.json"
BIN_FILE="${SCRIPT_DIR}/bin/akira-system"
PREV_BIN="${SCRIPT_DIR}/bin/akira-system.prev"
LOCK_FILE="${SCRIPT_DIR}/.akira/akira.lock"
REPO="https://github.com/notsnk7/akira-system"

baixar_repo() {
  local novo=".akira/repo" arquivo
  rm -rf "$novo" && mkdir -p "$novo" || return 1
  curl -fsSL --proto '=https' --connect-timeout 10 --max-time 120 "${REPO}/archive/refs/heads/main.tar.gz" \
    | tar -xz -C "$novo" --strip-components=1 || return 1
  [[ -s "$novo/release.json" && -s "$novo/atualizar.sh" ]] || return 1
  # Apenas os arquivos públicos necessários. Nunca copie ambiente, credenciais, binários ou Banco.
  [[ ! -L "$novo/lib" && ! -L lib ]] || return 1
  for arquivo in .gitignore README.md AVISOS.txt setup.sh start.sh atualizar.sh lib/akira_common.sh cliente.env.example config.json.template release.json; do
    [[ -f "$novo/$arquivo" && ! -L "$novo/$arquivo" && ! -L "$arquivo" && ! -d "$arquivo" ]] || return 1
  done
  mkdir -p lib || return 1
  for arquivo in .gitignore README.md AVISOS.txt setup.sh start.sh atualizar.sh lib/akira_common.sh cliente.env.example config.json.template release.json; do
    mv -f "$novo/$arquivo" "$arquivo" || return 1
  done
  rm -rf "$novo"
  if grep -qs 'notsnk7/akira-system' .git/config; then
    { timeout 60 git fetch -q origin main && git reset -q FETCH_HEAD; } >/dev/null 2>&1 9>&- || true
  fi
}

# Modo rollback para o binário anterior
if [[ "${1:-}" == "--rollback" ]]; then
  [[ -x "$PREV_BIN" ]] || akira_die "Nenhum binário anterior (bin/akira-system.prev) encontrado para rollback." 78
  tmp_rb="$(mktemp "${SCRIPT_DIR}/bin/.rollback.XXXXXX")"
  cp -f "$PREV_BIN" "$tmp_rb"
  chmod 755 "$tmp_rb"
  mv -f "$tmp_rb" "$BIN_FILE"
  akira_log "Rollback concluído com sucesso."
  "$BIN_FILE" --versao || true
  exit 0
fi

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  cat << 'EOF'
Uso: ./atualizar.sh [--rollback]

Baixa de novo todos os scripts do repositório e atualiza o binário da Akira
usando a credencial atual (.akira/credencial.json), sem pedir a chave novamente
e preservando config.json, .env, Banco/ e sessões.
Use --rollback para voltar ao binário anterior se necessário.
EOF
  exit 0
fi

[[ -f "$CRED_FILE" ]] || akira_die ".akira/credencial.json não encontrado. Execute ./setup.sh primeiro." 78

# Garante que o bot esteja parado antes da troca do binário
if akira_check_cmd flock && [[ -f "$LOCK_FILE" ]]; then
  exec 9>"$LOCK_FILE"
  if ! flock -n 9; then
    akira_die "Pare o bot antes de executar ./atualizar.sh." 75
  fi
fi

if [[ "${AKIRA_SCRIPTS_NOVOS:-0}" != "1" ]]; then
  akira_log "Baixando o repositório de novo..."
  if baixar_repo; then
    AKIRA_SCRIPTS_NOVOS=1 exec bash ./atualizar.sh
  fi
  akira_warn "Não consegui baixar o repositório do GitHub. Seguindo com os scripts desta pasta."
fi

[[ -f "$RELEASE_FILE" ]] || akira_die "release.json não encontrado na raiz." 78

akira_log "Verificando disponibilidade do distribuidor (${ORIGIN})..."
akira_check_readyz "$ORIGIN" || exit 75

MANIFEST_INFO="$(mktemp)"
chmod 600 "$MANIFEST_INFO"
trap 'rm -f "$MANIFEST_INFO"' EXIT

akira_log "Validando manifesto contra release.json..."
akira_verify_manifest "$ORIGIN" "$RELEASE_FILE" "$ARCH" "$MANIFEST_INFO" || exit 78

EXPECTED_SHA="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["sha256"])' "$MANIFEST_INFO")"
EXPECTED_BYTES="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["bytes"])' "$MANIFEST_INFO")"

akira_log "Baixando atualização (${EXPECTED_BYTES} bytes)..."
akira_download_binary "$ORIGIN" "$CRED_FILE" "$ARCH" "$EXPECTED_SHA" "$EXPECTED_BYTES" "$BIN_FILE" || exit 1

akira_log "Validando novo binário..."
"$BIN_FILE" --versao || true
"$BIN_FILE" --checar || akira_warn "A checagem pós-atualização retornou alerta."

akira_log "Atualização concluída preservando config.json, Banco/ e credenciais."
