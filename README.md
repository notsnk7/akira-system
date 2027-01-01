# Akira MD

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
./start.sh --avisos      # mostra as licenças dos componentes de terceiros
./atualizar.sh           # baixa os scripts e o binário novos, preservando config.json, .env, Banco/ e credencial
./atualizar.sh --rollback # volta para o binário anterior (bin/akira-system.prev)
```

No WhatsApp, `#menu` mostra os comandos, `#menu info` explica cada sistema e `#changelogs` mostra o que mudou em cada versão.

## Personalizar os menus da Akira

Edite `Banco/padrao.json` na instalação do bot e salve em UTF-8 com até 64 KiB. A próxima consulta lê a alteração. O arquivo vem com o visual da Akira 0.10 e o emoji 🤍. Se o arquivo faltar na inicialização, o bot cria o modelo. Se o JSON estiver inválido, o bot usa a cópia interna e preserva o arquivo para você corrigir. Um campo vazio ou com tipo incorreto usa o padrão daquele campo.

### Banners

Cada entrada tem `url` e `type`. Use um link direto HTTP/HTTPS ou um arquivo dentro de `Banco/`, com até 16 MiB. Para JPEG ou PNG use `img`. Para MP4 em repetição ou GIF use `gif`. O GIF original requer `ffmpeg`. Para dar uma capa própria ao menu de administração, salve a imagem como `Banco/adm.jpg` e altere apenas o objeto `adm` para `{"url": "Banco/adm.jpg", "type": "img"}`.

| Campo | Onde aparece |
| --- | --- |
| `menu` | Menu principal e capa geral dos submenus |
| `info` | `#menu info`, com os guias, o histórico e a ajuda de comandos |
| `scripts` | `#menu scripts`, quando houver scripts visíveis para você |
| `geral`, `figurinhas`, `download`, `brincadeiras` | `#menu geral`, `#menu figurinhas`, `#menu downloads` e `#menu brincadeiras` |
| `gold`, `emojigold`, `grupo` | `#menu gold`, `#menu emojigold` e `#menu grupo` |
| `adm`, `aluguel`, `dono` | `#menu adm`, `#menu aluguel` e `#menu dono` |
| `status1`, `infobot`, `proprietario`, `criador` | `#status`, `#infobot`, `#dono` e `#criador`. Deixe a URL vazia para manter só o texto |

Os submenus com `Banco/Banner.jpg` herdam a capa geral. A Akira tenta a capa específica, a geral, a configurada por `#config-bot -fotomenu` e o banner original, nessa ordem. Se o envio de mídia falhar, o texto continua disponível. `#config-bot -fotomenu off` desliga as capas e `#config-bot -fotomenu padrao` volta ao tema.

### Texto e erros

Em `estiloMenu`, `tituloPrefix` define a moldura do título. `separadorSecao` separa o título da lista. `comandosCabecalho`, `formatoComando` e `comandosRodape` formatam a lista. `infoLinha` define a descrição ao consultar um comando, como `#menu ping` ou `#infocmd ban`. A lista mantém os comandos e permissões do bot.

| Marcador | Valor |
| --- | --- |
| `{EMOJI}`, `{TITULO}` | Emoji do tema e título do menu |
| `{PREFIXO}`, `{COMANDO}` | Prefixo em uso e nome do comando ou atalho do submenu |
| `{DESCRICAO}` | Argumentos de uso em itálico, quando houver |
| `{INFO}` | Descrição do comando ou nome da categoria na lista principal |
| `{SUGESTAO}` | Nome sugerido em `erroComandoSugestao` |

O campo `erroComando` controla o aviso de comando inexistente. `erroComandoSugestao` é usado quando há um nome parecido. Com o prefixo `!`, o aviso padrão para `!teste` é `❌ O comando *!teste* não existe. Veja a lista em *!menu*.` Para testar as alterações, use o seu prefixo em `#menu`, `#menu info`, `#menu adm`, `#menu ping` e `#teste`.


### Histórico de versões

Use `#changelogs 0.10` para ver as mudanças da Akira 0.10. O comando também atende por `#changelog` e `#novidades`. A ficha fica em `#infocmd changelogs`.

O histórico está em `Banco/.changelogs.json`. Se ele não aparecer no gerenciador, ative a exibição de arquivos ocultos. Ao iniciar, a Akira acrescenta as versões ausentes e mantém os registros que já existem. Se o JSON não puder ser interpretado, ela consulta o histórico interno.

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

O script de instalação e atualização **nunca** sobrescreve `Banco/bot.db`, `Banco/sessao.db`, `Banco/textos_gold.json`, `Banco/textos_ativacoes.json`, `Banco/Banner.jpg`, `Banco/padrao.json`, `Banco/.changelogs.json` ou um `config.json` já existente. Os créditos e licenças de terceiros saem com `./start.sh --avisos`.
