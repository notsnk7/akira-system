# Akira MD (`0.9`)

Instalador e scripts de execução oficiais da **Akira MD** para Linux (VPS, servidor dedicado ou painel de hospedagem com console).

## Requisitos

- Linux `x86_64` (`amd64`) ou `aarch64` (`arm64`)
- `git`, `bash`, `curl`, `tar`, `python3`, `sha256sum` e certificados TLS atualizados
- `ffmpeg` (recomendado para comandos de mídia e figurinhas)

Não é necessário instalar Rust, Cargo, Node.js nem Docker no servidor do cliente.

## Instalação rápida (Linux / VPS)

```bash
git clone https://github.com/notsnk7/akira-system.git && cd akira-system && chmod +x setup.sh start.sh atualizar.sh && ./setup.sh
```

## Instalação em painel de hospedagem (não interativa)

Defina as variáveis privadas no ambiente do painel e rode:

```bash
AKIRA_SEM_INTERACAO=1 bash ./setup.sh
```

| Variável | Obrigatória | Padrão | Descrição |
| --- | :---: | --- | --- |
| `AKIRA_SEM_INTERACAO` | Sim | `0` | Use `1` para pular perguntas |
| `AKIRA_KEY` | **Sim** | — | Chave de compra (nunca é gravada em disco) |
| `AKIRA_NUMERO_DONO` | **Sim** | — | Número do dono com DDI (apenas dígitos, ex.: `5511999999999`) |
| `AKIRA_NOME_BOT` | Não | `Akira MD` | Nome exibido pelo bot |
| `AKIRA_NICK_DONO` | Não | `Dono` | Apelido do dono |
| `AKIRA_PREFIXO` | Não | `#` | Prefixo dos comandos |
| `AKIRA_CONEXAO` | Não | `qr` | Método de conexão: `qr` ou `code` |
| `AKIRA_NUMERO_BOT` | Se `code` | — | Número do WhatsApp do bot com DDI |
| `AKIRA_FUSO_UTC` | Não | `-4` | Fuso horário inteiro (ex.: `-3`, `-4`) |

As integrações da Bronxys, Zero Two e GitHub são administradas pelo distribuidor. As integrações locais opcionais `TERMAI_KEY` e `MP_PAYER_EMAIL` podem ser configuradas em `.env` com base em `cliente.env.example`.

Os dados necessários para cada consulta ou upload centralizado passam pelo distribuidor e pelos provedores. `#upload` sem número envia a todos os provedores, inclusive ao repositório público do GitHub. `#upload 2` seleciona a Bronxys e `#upload 3` seleciona o GitHub. Use só arquivos autorizados para publicação. Essas duas opções têm limite de 16 MiB por arquivo. A sessão do WhatsApp permanece local.

Dois recursos usam serviços públicos de fora, direto da sua hospedagem: as Boas-vindas 2 (Canvas) mandam o número de quem entrou, o nome do grupo e o link da foto para `api.popcat.xyz`, e a figurinha `qc` manda o texto, o nome e o link da foto para `quote.yuri.ly` ou `bot.lyo.su`. O endereço, os fundos e os títulos do Canvas ficam na seção `bemvindo` de `Banco/textos_ativacoes.json`.

## Uso no dia a dia

```bash
./start.sh               # inicia o bot (com lock contra instância dupla)
./start.sh --versao      # mostra a versão instalada ou, sem binário, a do pacote
./start.sh --checar      # valida config.json sem acessar a rede
./start.sh --verificar   # testa a licença sem abrir o WhatsApp (bot parado)
./atualizar.sh           # baixa os scripts e o binário novos, preservando config.json, .env, Banco/ e credencial
./atualizar.sh --rollback # volta para o binário anterior (bin/akira-system.prev)
```

## Atualização

Quando sai uma versão nova, o bot avisa no privado do dono. Dá para atualizar de dois jeitos:

- pelo WhatsApp: `#atualizarbot`
- pelo terminal, com o bot parado: `bash atualizar.sh`

O `atualizar.sh` baixa de novo todos os scripts do repositório antes de trocar o binário, mesmo em pasta sem `.git`. Se você mexeu em algum script, a mudança é sobrescrita.

Se a sua pasta é antiga e aparece "build divergente", troque só o arquivo `atualizar.sh` pelo deste repositório e rode `bash atualizar.sh` outra vez.

Para não receber os avisos, use `#avisoupdate off` (ou `0`). Para ver a sua chave escondida, a validade e quantos bots ela atende, use `#mykey`.

## Códigos de saída do `start.sh`

- `0` — encerramento normal.
- `10` — atualização pedida pelo `atualizarbot` (atualiza e religa sozinho).
- `1` — reinício solicitado ou falha do processo (reinicia automaticamente até `AKIRA_MAX_RESTARTS`, padrão `5`).
- `64` — argumento inválido.
- `75` — serviço indisponível ou licença já em uso por outra execução (tenta de novo a cada 30 s).
- `78` — configuração ou licença recusada (não reinicia em loop).

## Recuperação de erros HTTP

- **403:** chave inválida, licença expirada/suspensa ou limite de instalações atingido. Confirme com o suporte ou libere uma vaga no painel.
- **409:** outra execução já está usando esta instalação. Pare o processo anterior e aguarde alguns segundos.
- **426:** versão desatualizada para a política da sua licença. Pare o bot e execute `./atualizar.sh`.
- **429:** excesso de tentativas. Aguarde alguns segundos antes de tentar novamente.
- **503:** distribuidor ou API de licenças temporariamente indisponível. Tente novamente em instantes.

## Arquivos preservados

O script de instalação e atualização **nunca** sobrescreve `Banco/bot.db`, `Banco/sessao.db`, `Banco/textos_gold.json`, `Banco/textos_ativacoes.json`, `Banco/Banner.jpg` ou um `config.json` já existente. Os créditos e licenças de terceiros estão em `AVISOS.txt`.
