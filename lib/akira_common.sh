#!/usr/bin/env bash
# Utilitários compartilhados da Akira MD (sem eval, sem source de dados externos, sem segredos em CLI)

AKIRA_DEFAULT_ORIGIN="https://akira-md.discloud.app"

akira_resolve_origin() {
  if [[ "${AKIRA_ALLOW_LOOPBACK_TEST:-0}" == "1" && -n "${AKIRA_TEST_ORIGIN:-}" ]]; then
    if [[ "$AKIRA_TEST_ORIGIN" =~ ^http://127\.0\.0\.1:[0-9]{2,5}$ ]]; then
      printf '%s' "$AKIRA_TEST_ORIGIN"
      return 0
    fi
    akira_die "AKIRA_TEST_ORIGIN inválido para modo de teste loopback."
  fi
  printf '%s' "$AKIRA_DEFAULT_ORIGIN"
}

akira_log() {
  printf '[akira] %s\n' "$*"
}

akira_warn() {
  printf '[akira][aviso] %s\n' "$*" >&2
}

akira_err() {
  printf '[akira][erro] %s\n' "$*" >&2
}

akira_die() {
  akira_err "$*"
  exit "${2:-1}"
}

akira_check_cmd() {
  command -v "$1" >/dev/null 2>&1
}

akira_require_runtime_deps() {
  local missing=()
  for c in curl python3 sha256sum uname mktemp mv chmod; do
    if ! akira_check_cmd "$c"; then
      missing+=("$c")
    fi
  done
  if (( ${#missing[@]} > 0 )); then
    akira_die "Dependências ausentes: ${missing[*]}. Instale-as antes de continuar." 78
  fi
  if ! akira_check_cmd ffmpeg; then
    akira_warn "ffmpeg não encontrado. Comandos de mídia/figurinhas podem falhar até instalá-lo."
  fi
}

akira_detect_arch() {
  local raw
  raw="$(uname -m)"
  case "$raw" in
    x86_64|amd64) printf 'x86_64' ;;
    aarch64|arm64) printf 'aarch64' ;;
    *) akira_die "Arquitetura Linux não suportada: '$raw'. Use x86_64 (amd64) ou aarch64 (arm64)." 78 ;;
  esac
}

akira_explain_http_error() {
  local code="$1"
  local body_file="${2:-}"
  local api_err=""
  if [[ -n "$body_file" && -s "$body_file" ]]; then
    api_err="$(python3 - "$body_file" << 'PY' 2>/dev/null || true
import json, sys
try:
    with open(sys.argv[1], 'r', encoding='utf-8') as f:
        d = json.load(f)
    e = d.get('error') or d.get('erro') or ''
    if isinstance(e, str):
        print(e[:80])
except Exception:
    pass
PY
)"
  fi

  case "$code" in
    403)
      akira_err "Acesso recusado (HTTP 403${api_err:+ · $api_err})."
      akira_err "Verifique se a chave está correta, se a licença está ativa/não expirada e se há vaga livre no seu plano."
      ;;
    409)
      akira_err "Conflito de execução ou dispositivo (HTTP 409${api_err:+ · $api_err})."
      akira_err "Já existe outra instância ativa usando essa instalação. Pare o processo anterior antes de iniciar novamente."
      ;;
    426)
      akira_err "Atualização obrigatória (HTTP 426${api_err:+ · $api_err})."
      akira_err "Execute './atualizar.sh' para baixar a versão compatível com a política da sua licença."
      ;;
    429)
      akira_err "Muitas requisições em pouco tempo (HTTP 429${api_err:+ · $api_err})."
      akira_err "Aguarde alguns segundos antes de tentar novamente."
      ;;
    503)
      akira_err "Serviço temporariamente indisponível (HTTP 503${api_err:+ · $api_err})."
      akira_err "O distribuidor ou a API de licenças está em manutenção/indisponível. Tente novamente em instantes."
      ;;
    000)
      akira_err "Falha de conexão com o distribuidor (verifique internet, DNS e certificados TLS)."
      ;;
    *)
      akira_err "Resposta inesperada do servidor (HTTP ${code}${api_err:+ · $api_err})."
      ;;
  esac
}

akira_ensure_private_dir() {
  local dir="$1"
  mkdir -p "$dir"
  chmod 700 "$dir"
}

akira_write_atomic_600() {
  local target="$1"
  local content="$2"
  local dir tmp
  dir="$(dirname "$target")"
  akira_ensure_private_dir "$dir"
  tmp="$(mktemp "${dir}/.tmp.XXXXXX")"
  chmod 600 "$tmp"
  printf '%s' "$content" > "$tmp"
  mv -f "$tmp" "$target"
  chmod 600 "$target"
}

akira_get_or_create_install_id() {
  local cred_file="$1"
  local id_file="$2"
  local existing=""

  if [[ -f "$cred_file" ]]; then
    existing="$(python3 - "$cred_file" << 'PY' 2>/dev/null || true
import json, re, sys
with open(sys.argv[1], 'r', encoding='utf-8') as f:
    d = json.load(f)
v = d.get('install_id', '')
if isinstance(v, str) and re.fullmatch(r'[0-9a-f]{32}', v):
    print(v)
PY
)"
  fi

  if [[ -z "$existing" && -f "$id_file" ]]; then
    existing="$(tr -d ' \r\n' < "$id_file")"
    if ! [[ "$existing" =~ ^[0-9a-f]{32}$ ]]; then
      existing=""
    fi
  fi

  if [[ -z "$existing" ]]; then
    existing="$(python3 -c 'import secrets; print(secrets.token_hex(16))')"
    akira_write_atomic_600 "$id_file" "$existing"
  fi

  printf '%s' "$existing"
}

# Carrega apenas variáveis permitidas de integração do cliente a partir de .env (sem source/eval)
akira_load_client_env() {
  local env_file="$1"
  [[ -f "$env_file" ]] || return 0

  local line key val
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    [[ -z "$line" || "$line" =~ ^[[:space:]]*# ]] && continue
    [[ "$line" == *=* ]] || continue
    key="${line%%=*}"
    val="${line#*=}"
    key="${key#"${key%%[![:space:]]*}"}"
    key="${key%"${key##*[![:space:]]}"}"
    case "$key" in
      BRONXYS_KEY|ZERO_TWO_KEY|TERMAI_KEY|MP_PAYER_EMAIL|GITHUB_TOKEN)
        # Remove aspas simples ou duplas externas se presentes
        if [[ "$val" =~ ^\"(.*)\"$ ]]; then
          val="${BASH_REMATCH[1]}"
        elif [[ "$val" =~ ^\'(.*)\'$ ]]; then
          val="${BASH_REMATCH[1]}"
        fi
        if [[ -z "${!key:-}" ]]; then
          export "$key=$val"
        fi
        ;;
      *)
        ;;
    esac
  done < "$env_file"
}

akira_baixar_scripts() {
  akira_check_cmd git && [[ -d .git ]] || return 1
  git fetch --quiet origin main \
    && git -c user.name=akira -c user.email=akira@localhost stash push --quiet -- . ':!Banco' \
    && git reset --quiet FETCH_HEAD \
    && git checkout --quiet -- . ':!Banco'
}

akira_curl_common_flags() {
  local origin="$1"
  CURL_FLAGS=(--silent --show-error --max-time 30 --max-redirs 0)
  if [[ "$origin" == https://* ]]; then
    CURL_FLAGS+=(--proto '=https' --tlsv1.2)
  else
    CURL_FLAGS+=(--proto '=http')
  fi
}

akira_check_readyz() {
  local origin="$1"
  local tmp_body code
  tmp_body="$(mktemp)"
  akira_curl_common_flags "$origin"
  code="$(curl "${CURL_FLAGS[@]}" -o "$tmp_body" -w '%{http_code}' "${origin}/readyz" || echo "000")"
  if [[ "$code" != "200" ]]; then
    akira_explain_http_error "$code" "$tmp_body"
    rm -f "$tmp_body"
    return 1
  fi
  if ! python3 - "$tmp_body" << 'PY'
import json, sys
with open(sys.argv[1], 'r', encoding='utf-8') as f:
    d = json.load(f)
assert d.get('ok') is True
PY
  then
    rm -f "$tmp_body"
    akira_err "O distribuidor respondeu /readyz inválido (ponte não está pronta)."
    return 1
  fi
  rm -f "$tmp_body"
  return 0
}

akira_verify_manifest() {
  local origin="$1"
  local release_file="$2"
  local arch="$3"
  local out_file="$4"
  local tmp_body code
  tmp_body="$(mktemp)"
  akira_curl_common_flags "$origin"
  code="$(curl "${CURL_FLAGS[@]}" -o "$tmp_body" -w '%{http_code}' "${origin}/v1/manifesto" || echo "000")"
  if [[ "$code" != "200" ]]; then
    akira_explain_http_error "$code" "$tmp_body"
    rm -f "$tmp_body"
    return 1
  fi

  if ! python3 - "$tmp_body" "$release_file" "$origin" "$arch" "$out_file" << 'PY'
import json, re, sys
manifest_path, release_path, expected_origin, arch, out_path = sys.argv[1:6]
with open(manifest_path, 'r', encoding='utf-8') as f:
    m = json.load(f)
with open(release_path, 'r', encoding='utf-8') as f:
    r = json.load(f)

if m.get('origem') != expected_origin:
    print(f"origem divergente: servidor='{m.get('origem')}' esperado='{expected_origin}'", file=sys.stderr)
    sys.exit(2)

ma = (m.get('arquivos') or {}).get(arch)
ra = (r.get('arquivos') or {}).get(arch)
if not isinstance(ma, dict) or not isinstance(ra, dict):
    print(f"arquitetura '{arch}' ausente no manifesto ou em release.json", file=sys.stderr)
    sys.exit(3)

if m.get('build') != r.get('build'):
    print(f"build divergente: servidor='{m.get('build')}' release.json='{r.get('build')}'", file=sys.stderr)
    sys.exit(4)

sha = ma.get('sha256', '')
nbytes = ma.get('bytes')
if not isinstance(sha, str) or not re.fullmatch(r'[0-9a-f]{64}', sha):
    print("sha256 inválido no manifesto", file=sys.stderr)
    sys.exit(5)
if not isinstance(nbytes, int) or nbytes <= 0:
    print("bytes inválido no manifesto", file=sys.stderr)
    sys.exit(6)

if sha != ra.get('sha256') or nbytes != ra.get('bytes'):
    print("hash ou tamanho do manifesto diverge de release.json", file=sys.stderr)
    sys.exit(7)

with open(out_path, 'w', encoding='utf-8') as out:
    json.dump({'versao': m.get('versao'), 'build': m.get('build'), 'sha256': sha, 'bytes': nbytes}, out)
PY
  then
    rm -f "$tmp_body"
    akira_err "Falha ao validar manifesto contra release.json."
    return 1
  fi
  rm -f "$tmp_body"
  return 0
}

akira_download_binary() {
  local origin="$1"
  local cred_file="$2"
  local arch="$3"
  local expected_sha="$4"
  local expected_bytes="$5"
  local dest_bin="$6"

  local bin_dir tmp_bin tmp_hdr tmp_req code header_sha actual_bytes actual_sha
  bin_dir="$(dirname "$dest_bin")"
  mkdir -p "$bin_dir"
  tmp_bin="$(mktemp "${bin_dir}/.akira-dl.XXXXXX")"
  tmp_hdr="$(mktemp)"
  tmp_req="$(mktemp)"
  chmod 600 "$tmp_req" "$tmp_hdr" "$tmp_bin"

  # Monta JSON exato {token, install_id, arch} sem expor token na linha de comando
  python3 - "$cred_file" "$arch" "$tmp_req" << 'PY'
import json, sys
with open(sys.argv[1], 'r', encoding='utf-8') as f:
    c = json.load(f)
payload = {
    'token': c['token'],
    'install_id': c['install_id'],
    'arch': sys.argv[2],
}
with open(sys.argv[3], 'w', encoding='utf-8') as out:
    json.dump(payload, out, separators=(',', ':'))
PY

  akira_curl_common_flags "$origin"
  code="$(curl "${CURL_FLAGS[@]}" \
    --max-time 180 \
    -D "$tmp_hdr" \
    -o "$tmp_bin" \
    -w '%{http_code}' \
    -H 'Content-Type: application/json' \
    --data-binary "@${tmp_req}" \
    "${origin}/v1/baixar" || echo "000")"
  rm -f "$tmp_req"

  if [[ "$code" != "200" ]]; then
    akira_explain_http_error "$code" "$tmp_bin"
    rm -f "$tmp_bin" "$tmp_hdr"
    return 1
  fi

  # Verifica Content-Type (não pode ser JSON em sucesso)
  if grep -i '^content-type:.*json' "$tmp_hdr" >/dev/null 2>&1; then
    rm -f "$tmp_bin" "$tmp_hdr"
    akira_err "O servidor devolveu JSON em vez do binário ELF."
    return 1
  fi

  # Verifica magic bytes ELF (\x7fELF)
  if ! python3 - "$tmp_bin" << 'PY'
import sys
with open(sys.argv[1], 'rb') as f:
    magic = f.read(4)
sys.exit(0 if magic == b'\x7fELF' else 1)
PY
  then
    rm -f "$tmp_bin" "$tmp_hdr"
    akira_err "Arquivo baixado não é um executável ELF válido."
    return 1
  fi

  # Verifica tamanho exato
  actual_bytes="$(wc -c < "$tmp_bin" | tr -d ' ')"
  if [[ "$actual_bytes" != "$expected_bytes" ]]; then
    rm -f "$tmp_bin" "$tmp_hdr"
    akira_err "Tamanho divergente: recebido=${actual_bytes} bytes, esperado=${expected_bytes} bytes."
    return 1
  fi

  # Verifica SHA-256 do arquivo e do cabeçalho X-Akira-Sha256
  actual_sha="$(sha256sum "$tmp_bin" | awk '{print $1}')"
  if [[ "$actual_sha" != "$expected_sha" ]]; then
    rm -f "$tmp_bin" "$tmp_hdr"
    akira_err "SHA-256 divergente! Download descartado por segurança."
    return 1
  fi

  header_sha="$(awk -F: 'tolower($1)=="x-akira-sha256"{gsub(/[ \r\n]/,"",$2); print tolower($2)}' "$tmp_hdr" | tail -n 1)"
  rm -f "$tmp_hdr"
  if [[ -n "$header_sha" && "$header_sha" != "$expected_sha" ]]; then
    rm -f "$tmp_bin"
    akira_err "Cabeçalho X-Akira-Sha256 diverge do manifesto! Download descartado."
    return 1
  fi

  # Backup do binário anterior e troca atômica no mesmo diretório
  if [[ -f "$dest_bin" ]]; then
    cp -f "$dest_bin" "${dest_bin}.prev"
    chmod 755 "${dest_bin}.prev" || true
  fi
  chmod 755 "$tmp_bin"
  mv -f "$tmp_bin" "$dest_bin"
  return 0
}
