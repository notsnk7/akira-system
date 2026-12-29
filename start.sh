#!/usr/bin/env bash
set -euo pipefail
umask 077

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# shellcheck source=lib/akira_common.sh
source "${SCRIPT_DIR}/lib/akira_common.sh"

BIN_FILE="${SCRIPT_DIR}/bin/akira-system"
CONFIG_FILE="${SCRIPT_DIR}/config.json"
CRED_FILE="${SCRIPT_DIR}/.akira/credencial.json"
LOCK_FILE="${SCRIPT_DIR}/.akira/akira.lock"
ENV_FILE="${SCRIPT_DIR}/.env"

MAX_RESTARTS="${AKIRA_MAX_RESTARTS:-5}"

[[ -x "$BIN_FILE" ]] || akira_die "Binário bin/akira-system não encontrado ou sem permissão. Execute ./setup.sh primeiro." 78
[[ -f "$CONFIG_FILE" ]] || akira_die "config.json não encontrado. Execute ./setup.sh primeiro." 78
[[ -f "$CRED_FILE" ]] || akira_die ".akira/credencial.json não encontrado. Execute ./setup.sh primeiro." 78

akira_load_client_env "$ENV_FILE"

# Modos auxiliares diretos (sem loop de reinício)
if (( $# > 0 )); then
  case "$1" in
    --versao|--checar|--verificar)
      exec "$BIN_FILE" "$@"
      ;;
  esac
fi

akira_ensure_private_dir "${SCRIPT_DIR}/.akira"

# Impede duas instâncias simultâneas
if akira_check_cmd flock; then
  exec 9>"$LOCK_FILE"
  if ! flock -n 9; then
    akira_die "Já existe uma instância da Akira em execução neste diretório." 75
  fi
fi

CHILD_PID=""
STOP_REQUESTED=0

handle_signal() {
  STOP_REQUESTED=1
  if [[ -n "$CHILD_PID" ]] && kill -0 "$CHILD_PID" 2>/dev/null; then
    kill -TERM "$CHILD_PID" 2>/dev/null || true
    wait "$CHILD_PID" 2>/dev/null || true
  fi
  exit 0
}

trap handle_signal SIGTERM SIGINT

restarts=0
while true; do
  akira_log "Iniciando Akira MD..."
  set +e
  "$BIN_FILE" &
  CHILD_PID=$!
  wait "$CHILD_PID"
  code=$?
  CHILD_PID=""
  set -e

  if [[ "$STOP_REQUESTED" == "1" ]]; then
    exit 0
  fi

  case "$code" in
    0)
      akira_log "Encerramento normal (código 0)."
      exit 0
      ;;
    1)
      restarts=$((restarts + 1))
      if (( restarts > MAX_RESTARTS )); then
        akira_die "Limite de ${MAX_RESTARTS} reinícios atingido (código 1). Verifique os logs antes de reiniciar." 1
      fi
      delay=$((restarts * 3))
      akira_warn "Processo encerrou com código 1. Tentativa ${restarts}/${MAX_RESTARTS} em ${delay}s..."
      sleep "$delay"
      ;;
    64)
      akira_die "Argumento inválido (código 64). Verifique os parâmetros de execução." 64
      ;;
    75)
      akira_die "Serviço indisponível ou licença já em uso por outra execução (código 75). Aguarde e tente novamente." 75
      ;;
    78)
      akira_die "Configuração ou licença recusada (código 78). Revise config.json ou contate o suporte. Sem reinício automático." 78
      ;;
    *)
      akira_die "Processo encerrou com código inesperado: ${code}." "$code"
      ;;
  esac
done
