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
TEMPLATE_FILE="${SCRIPT_DIR}/config.json.template"
CONFIG_FILE="${SCRIPT_DIR}/config.json"
CRED_DIR="${SCRIPT_DIR}/.akira"
CRED_FILE="${CRED_DIR}/credencial.json"
INSTALL_ID_FILE="${CRED_DIR}/install_id"
BIN_FILE="${SCRIPT_DIR}/bin/akira-system"

[[ -f "$RELEASE_FILE" ]] || akira_die "Arquivo release.json não encontrado na raiz." 78
[[ -f "$TEMPLATE_FILE" ]] || akira_die "Arquivo config.json.template não encontrado na raiz." 78

NON_INTERACTIVE="${AKIRA_SEM_INTERACAO:-0}"
for arg in "$@"; do
  case "$arg" in
    --nao-interativo|--non-interactive) NON_INTERACTIVE=1 ;;
    --ajuda|-h|--help)
      cat << 'EOF'
Uso: ./setup.sh [--nao-interativo]

Variáveis para modo não interativo (painéis de hospedagem):
  AKIRA_SEM_INTERACAO=1
  AKIRA_KEY=<chave de compra>
  AKIRA_NOME_BOT="Akira MD"
  AKIRA_NICK_DONO="Dono"
  AKIRA_NUMERO_DONO="5511999999999"
  AKIRA_PREFIXO="#"
  AKIRA_CONEXAO="qr"          # qr ou code
  AKIRA_NUMERO_BOT=""         # obrigatório se AKIRA_CONEXAO=code
  AKIRA_FUSO_UTC="-3"
EOF
      exit 0
      ;;
  esac
done

akira_log "Akira MD · Instalação (${ARCH})"
akira_log "Verificando disponibilidade do distribuidor (${ORIGIN})..."
akira_check_readyz "$ORIGIN" || exit 75

MANIFEST_INFO="$(mktemp)"
chmod 600 "$MANIFEST_INFO"
trap 'rm -f "$MANIFEST_INFO"' EXIT

akira_log "Validando manifesto contra release.json..."
akira_verify_manifest "$ORIGIN" "$RELEASE_FILE" "$ARCH" "$MANIFEST_INFO" || exit 78

EXPECTED_SHA="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["sha256"])' "$MANIFEST_INFO")"
EXPECTED_BYTES="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["bytes"])' "$MANIFEST_INFO")"

# Coleta de configuração do cliente
NOME_BOT="${AKIRA_NOME_BOT:-Akira MD}"
NICK_DONO="${AKIRA_NICK_DONO:-Dono}"
NUMERO_DONO="${AKIRA_NUMERO_DONO:-}"
PREFIXO="${AKIRA_PREFIXO:-#}"
CONEXAO="${AKIRA_CONEXAO:-qr}"
NUMERO_BOT="${AKIRA_NUMERO_BOT:-}"
FUSO_UTC="${AKIRA_FUSO_UTC:--3}"
PURCHASE_KEY="${AKIRA_KEY:-}"

if [[ "$NON_INTERACTIVE" != "1" ]]; then
  read -r -p "Nome do bot [${NOME_BOT}]: " input_nome || true
  [[ -n "$input_nome" ]] && NOME_BOT="$input_nome"

  read -r -p "Seu apelido (nick_dono) [${NICK_DONO}]: " input_nick || true
  [[ -n "$input_nick" ]] && NICK_DONO="$input_nick"

  read -r -p "Número do dono com DDI (ex.: 5511999999999): " input_dono || true
  [[ -n "$input_dono" ]] && NUMERO_DONO="$input_dono"

  read -r -p "Prefixo dos comandos [${PREFIXO}]: " input_pref || true
  [[ -n "$input_pref" ]] && PREFIXO="$input_pref"

  read -r -p "Método de conexão (qr ou code) [${CONEXAO}]: " input_con || true
  [[ -n "$input_con" ]] && CONEXAO="$input_con"

  if [[ "$CONEXAO" == "code" ]]; then
    read -r -p "Número do WhatsApp do bot com DDI (para pairing code): " input_bot || true
    [[ -n "$input_bot" ]] && NUMERO_BOT="$input_bot"
  fi

  read -r -p "Fuso horário UTC [${FUSO_UTC}]: " input_fuso || true
  [[ -n "$input_fuso" ]] && FUSO_UTC="$input_fuso"

  if [[ -z "$PURCHASE_KEY" ]]; then
    read -r -s -p "Chave de compra Akira (não será exibida): " PURCHASE_KEY || true
    printf '\n'
  fi
fi

# Normalização e validação básica dos campos
NUMERO_DONO="${NUMERO_DONO//[^0-9]/}"
NUMERO_BOT="${NUMERO_BOT//[^0-9]/}"
CONEXAO="$(printf '%s' "$CONEXAO" | tr '[:upper:]' '[:lower:]')"

[[ -n "$NUMERO_DONO" && ${#NUMERO_DONO} -ge 10 ]] || akira_die "Número do dono inválido. Informe apenas dígitos com DDI (ex.: 5511999999999)." 64
[[ "$CONEXAO" == "qr" || "$CONEXAO" == "code" ]] || akira_die "Método de conexão inválido: '$CONEXAO'. Use 'qr' ou 'code'." 64
if [[ "$CONEXAO" == "code" ]]; then
  [[ -n "$NUMERO_BOT" && ${#NUMERO_BOT} -ge 10 ]] || akira_die "Para conexão 'code', informe o número do bot com DDI." 64
fi
[[ "$FUSO_UTC" =~ ^-?[0-9]{1,2}$ ]] || akira_die "Fuso horário inválido: '$FUSO_UTC'. Use inteiro como -3 ou -4." 64
[[ "$PURCHASE_KEY" =~ ^[A-Za-z0-9._-]{24,128}$ ]] || akira_die "Chave de compra ausente ou com formato inválido." 64

# Garante install_id persistido ANTES da primeira ativação
INSTALL_ID="$(akira_get_or_create_install_id "$CRED_FILE" "$INSTALL_ID_FILE")"

# Ativa a licença via stdin/arquivo temporário 600 (nunca expõe chave em argv/logs)
TMP_REQ="$(mktemp)"
TMP_RESP="$(mktemp)"
chmod 600 "$TMP_REQ" "$TMP_RESP"

printf '%s' "$PURCHASE_KEY" | python3 -c "import json,sys; d={'key':sys.stdin.read().strip(),'install_id':sys.argv[1],'arch':sys.argv[2]}; open(sys.argv[3],'w',encoding='utf-8').write(json.dumps(d,separators=(',',':')))" "$INSTALL_ID" "$ARCH" "$TMP_REQ"
unset PURCHASE_KEY

akira_log "Ativando licença no distribuidor..."
akira_curl_common_flags "$ORIGIN"
HTTP_CODE="$(curl "${CURL_FLAGS[@]}" \
  -o "$TMP_RESP" \
  -w '%{http_code}' \
  -H 'Content-Type: application/json' \
  --data-binary "@${TMP_REQ}" \
  "${ORIGIN}/v1/ativar" || echo "000")"
rm -f "$TMP_REQ"

if [[ "$HTTP_CODE" != "200" ]]; then
  akira_explain_http_error "$HTTP_CODE" "$TMP_RESP"
  rm -f "$TMP_RESP"
  exit 78
fi

CRED_JSON="$(python3 - "$TMP_RESP" "$INSTALL_ID" "$ORIGIN" << 'PY'
import json, re, sys
with open(sys.argv[1], 'r', encoding='utf-8') as f:
    d = json.load(f)
if d.get('ok') is not True:
    print("Ativação recusada pelo servidor.", file=sys.stderr)
    sys.exit(2)
token = d.get('token', '')
if not isinstance(token, str) or not re.fullmatch(r'[0-9a-f]{64}', token):
    print("Token inválido recebido do servidor.", file=sys.stderr)
    sys.exit(3)
cred = {
    'install_id': sys.argv[2],
    'token': token,
    'origem': sys.argv[3],
}
print(json.dumps(cred, separators=(',', ':')))
PY
)"
rm -f "$TMP_RESP"

akira_write_atomic_600 "$CRED_FILE" "$CRED_JSON"
unset CRED_JSON
akira_log "Credencial salva com segurança em .akira/credencial.json (permissão 600)."

# Baixa e valida o binário compilado
akira_log "Baixando binário (${EXPECTED_BYTES} bytes)..."
akira_download_binary "$ORIGIN" "$CRED_FILE" "$ARCH" "$EXPECTED_SHA" "$EXPECTED_BYTES" "$BIN_FILE" || exit 1

# Gera config.json a partir do template sem sobrescrever Banco/ nem config existente se já houver
if [[ -f "$CONFIG_FILE" ]]; then
  akira_log "config.json já existe — preservando configurações atuais."
else
  python3 - "$TEMPLATE_FILE" "$CONFIG_FILE" "$NOME_BOT" "$NICK_DONO" "$NUMERO_DONO" "$PREFIXO" "$CONEXAO" "$NUMERO_BOT" "$FUSO_UTC" << 'PY'
import json, sys
tpl, out_path, nome_bot, nick_dono, numero_dono, prefixo, conexao, numero_bot, fuso = sys.argv[1:10]
with open(tpl, 'r', encoding='utf-8') as f:
    cfg = json.load(f)
cfg['nome_bot'] = nome_bot
cfg['nick_dono'] = nick_dono
cfg['numero_dono'] = numero_dono
cfg['prefixo'] = prefixo
cfg['conexao'] = conexao
cfg['numero_bot'] = numero_bot if conexao == 'code' else ''
cfg['fuso_utc'] = int(fuso)
cfg['pasta_dados'] = 'Banco'
with open(out_path, 'w', encoding='utf-8') as out:
    json.dump(cfg, out, indent=2, ensure_ascii=False)
    out.write('\n')
PY
  chmod 600 "$CONFIG_FILE"
  akira_log "config.json criado a partir de config.json.template."
fi

mkdir -p "${SCRIPT_DIR}/Banco"

# Validação final do binário
if [[ -x "$BIN_FILE" ]]; then
  akira_log "Validando binário instalado..."
  "$BIN_FILE" --versao || true
  "$BIN_FILE" --checar || akira_warn "A checagem inicial retornou alerta; revise config.json."
fi

akira_log "Instalação concluída! Para iniciar o bot, execute: ./start.sh"
