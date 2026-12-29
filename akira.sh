#!/usr/bin/env bash
set -euo pipefail
umask 077

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

SETUP_SCRIPT="${SCRIPT_DIR}/setup.sh"
START_SCRIPT="${SCRIPT_DIR}/start.sh"
UPDATE_SCRIPT="${SCRIPT_DIR}/atualizar.sh"
CRED_FILE="${SCRIPT_DIR}/.akira/credencial.json"
CONFIG_FILE="${SCRIPT_DIR}/config.json"
BIN_FILE="${SCRIPT_DIR}/bin/akira-system"

is_installed() {
  [[ -f "$CRED_FILE" && -f "$CONFIG_FILE" && -x "$BIN_FILE" ]]
}

show_help() {
  cat << 'EOF'
Akira MD — Gerenciador Único (akira.sh)

Uso:
  ./akira.sh                    Instala/configura (se novo) ou abre o menu
  ./akira.sh instalar           Instalação e configuração completa
  ./akira.sh --nao-interativo   Instalação via variáveis de ambiente (painéis)
  ./akira.sh iniciar            Inicia o bot
  ./akira.sh atualizar          Atualiza o binário preservando dados e config
  ./akira.sh rollback           Volta para o binário anterior
  ./akira.sh verificar          Valida config.json e testa a licença (bot parado)
  ./akira.sh versao             Mostra a versão do binário instalado
  ./akira.sh --ajuda            Mostra esta ajuda
EOF
}

cmd="${1:-}"
if (( $# > 0 )); then
  shift
fi

case "$cmd" in
  instalar|install|setup|configurar)
    exec bash "$SETUP_SCRIPT" "$@"
    ;;
  --nao-interativo|--non-interactive)
    exec bash "$SETUP_SCRIPT" --nao-interativo "$@"
    ;;
  iniciar|start)
    exec bash "$START_SCRIPT" "$@"
    ;;
  atualizar|update)
    exec bash "$UPDATE_SCRIPT" "$@"
    ;;
  rollback)
    exec bash "$UPDATE_SCRIPT" --rollback "$@"
    ;;
  verificar|check)
    bash "$START_SCRIPT" --checar
    exec bash "$START_SCRIPT" --verificar
    ;;
  versao|version|--versao)
    exec bash "$START_SCRIPT" --versao
    ;;
  --ajuda|-h|--help|ajuda|help)
    show_help
    exit 0
    ;;
  "")
    if ! is_installed; then
      exec bash "$SETUP_SCRIPT"
    fi

    while true; do
      printf '\n=== Akira MD ===\n'
      printf '1) Iniciar bot\n'
      printf '2) Atualizar binário\n'
      printf '3) Rollback (versão anterior)\n'
      printf '4) Verificar licença e config\n'
      printf '5) Reconfigurar / reinstalar\n'
      printf '0) Sair\n'
      read -r -p "Escolha uma opção [1]: " choice || exit 0
      choice="${choice:-1}"
      case "$choice" in
        1) exec bash "$START_SCRIPT" ;;
        2) bash "$UPDATE_SCRIPT" ;;
        3) bash "$UPDATE_SCRIPT" --rollback ;;
        4)
          bash "$START_SCRIPT" --checar || true
          bash "$START_SCRIPT" --verificar || true
          ;;
        5) bash "$SETUP_SCRIPT" ;;
        0) exit 0 ;;
        *) printf 'Opção inválida.\n' ;;
      esac
    done
    ;;
  *)
    printf 'Comando desconhecido: %s\n\n' "$cmd" >&2
    show_help >&2
    exit 64
    ;;
esac