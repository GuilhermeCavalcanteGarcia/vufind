# Execução e Configuração do Ambiente

> Guia de instalação e operação do VuFind (Linux Ubuntu/Debian). Fundamentado nos Capítulos 2 e 5 de `doc-vufinda.pdf`, **atualizado** para o VuFind 11.1.0 deste repositório (PHP ≥ 8.2, Solr 9.8.1, Java 17+).

Ver também: [architecture.md](architecture.md) · [dependencies.md](dependencies.md) · [integration.md](integration.md) · [debugging.md](debugging.md)

Convenções: `VUFIND_HOME` = raiz do código (`/usr/local/vufind` em produção; neste repositório, `~/ibict/integracao-bibliotecas/vufind`). `VUFIND_LOCAL_DIR` = `VUFIND_HOME/local`.

---

## 1. Pré-requisitos de instalação

Os comandos do livro foram validados em Debian 8/9 e Ubuntu 16 com VuFind 5. Para o VuFind 11.1 use um Ubuntu/Debian atual (LTS recente). Pacotes e versões: ver [dependencies.md](dependencies.md).

### 1.1 Sistema e Apache

```bash
sudo apt-get update
sudo apt-get dist-upgrade
sudo shutdown -r now                 # reiniciar para efetivar atualizações

sudo apt-get -y install apache2
sudo a2enmod rewrite                 # mod_rewrite é obrigatório (URLs amigáveis)
sudo systemctl reload apache2        # o livro usa /etc/init.d/apache2 force-reload
```

### 1.2 Banco de dados

O VuFind aceita MySQL/MariaDB e PostgreSQL. Exemplo com MySQL (o livro) — anote a senha de root, pois o instalador web a usará:

```bash
sudo apt-get -y install mysql-server        # ou mariadb-server
```

### 1.3 PHP e extensões

```bash
sudo apt-get -y install libapache2-mod-php php php-dev php-pear \
    php-mbstring php-gd php-intl php-json php-ldap php-mysql php-xml php-soap \
    php-curl php-zip php-xsl
```

> `php-xsl` é **indispensável** para o pipeline de importação (`import-xsl.php` usa `XSLTProcessor`). O livro não o lista, mas sem ele a importação XSLT falha. Ver [dependencies.md](dependencies.md).

### 1.4 Java (para o Solr)

O Solr 9.8.1 empacotado exige **Java 17 ou superior** (o livro cita Java 8 por ser VuFind 5):

```bash
sudo apt-get -y install openjdk-17-jdk
ls /usr/lib/jvm/                      # confirmar o caminho do JAVA_HOME
```

### 1.5 Obtenção do VuFind

**Opção A — tarball** (livro §2.2; ajuste a versão):

```bash
cd /tmp
wget https://github.com/vufind-org/vufind/releases/download/v11.1.0/vufind-11.1.0.tar.gz
tar xzvf vufind-11.1.0.tar.gz
sudo mv vufind-11.1.0 /usr/local/vufind
```

**Opção B — pacote DEB** (livro §2.3), instala em `/usr/local/vufind`:

```bash
wget https://github.com/vufind-org/vufind/releases/download/v11.1.0/vufind_11.1.0.deb
sudo dpkg -i vufind_11.1.0.deb
sudo apt-get install -f               # resolve dependências ausentes
```

**Opção C — clone deste repositório** (desenvolvimento):

```bash
cd ~/ibict/integracao-bibliotecas/vufind
composer install                      # também baixa o Solr (phing installsolr) via post-install-cmd
```

---

## 2. Configuração inicial

### 2.1 Script de instalação

```bash
cd /usr/local/vufind
php install.php
```

Perguntas feitas: diretório de configurações locais (padrão `VUFIND_HOME/local`), nome de módulo PHP customizado (opcional) e *base path* da URL (padrão `/vufind`). Em modo automático: `php install.php --use-defaults --non-interactive`.

O script gera `local/httpd-vufind.conf`. Ative-o no Apache e dê permissões de escrita:

```bash
# Permissões para o usuário do Apache (www-data)
sudo mkdir -p /usr/local/vufind/local/cache/cli
sudo chown -R www-data:www-data /usr/local/vufind/local/cache
sudo chown -R www-data:www-data /usr/local/vufind/local/config
sudo chmod 777 /usr/local/vufind/local/cache/cli    # permite CLI e web escreverem

# Apache 2.4+
sudo ln -s /usr/local/vufind/local/httpd-vufind.conf /etc/apache2/conf-enabled/vufind.conf
sudo systemctl reload apache2
```

> Se rodar scripts CLI (harvest/import) com outro usuário (ex.: o dono do projeto) e o Apache com `www-data`, ambos precisam escrever em `local/cache`. Veja [debugging.md](debugging.md).

### 2.2 Variáveis de ambiente

```bash
sudo tee /etc/profile.d/vufind.sh >/dev/null <<'EOF'
export JAVA_HOME="/usr/lib/jvm/java-17-openjdk-amd64"
export VUFIND_HOME="/usr/local/vufind"
export VUFIND_LOCAL_DIR="/usr/local/vufind/local"
EOF
source /etc/profile.d/vufind.sh
```

> O livro grafa `VuFind_HOME`/`VUFIND_HOME` de forma ambígua e aponta `VUFIND_HOME` para `.../local`. No código atual, `VUFIND_HOME` é a **raiz do código** e `VUFIND_LOCAL_DIR` é o diretório local.

### 2.3 Iniciar o Solr

```bash
cd /usr/local/vufind
./solr.sh start
```

### 2.4 Assistente web (`/Install/Home`)

Acesse `http://IP-DO-SERVIDOR/vufind/Install/Home`. Itens marcados em vermelho precisam ser corrigidos:

1. **Database** — escolha o SGBD, informe nome/usuário/senha do banco **a ser criado** e as credenciais de **root** do MySQL (que criará o banco e o usuário). Host `localhost` se local; IP (sem `http://`) se remoto. Senha de root errada faz a criação falhar.
2. **ILS** — para um portal de agregação sem circulação, escolha **NoILS**. Se persistir "fail", edite `local/config/vufind/NoILS.ini` e defina `mode = none` na seção de modo.
3. **Security** — clique em resolver (gera chaves/segredos).
4. Quando todos os itens estiverem verdes, o VuFind está apto a uso.

Para usar um ILS real (Koha, por exemplo), configure `[Catalog] driver = KohaRest` (ou `Koha`) em `config.ini` e o respectivo `KohaRest.ini`/`Koha.ini`.

### 2.5 Criar o banco por CLI (alternativa)

O núcleo possui um comando de criação de banco (`module/VuFindConsole/.../Install/DatabaseCommand.php`); consulte `php public/index.php install/database --help`.

---

## 3. Gerenciamento do Apache e do Solr

### 3.1 Apache

```bash
sudo systemctl start apache2
sudo systemctl stop apache2
sudo systemctl restart apache2
sudo systemctl reload apache2          # recarrega config sem derrubar conexões
sudo apache2ctl configtest             # valida sintaxe
```

### 3.2 Solr

```bash
cd $VUFIND_HOME
./solr.sh start
./solr.sh stop
./solr.sh restart
./solr.sh status
```

Variáveis lidas por `solr.sh` (podem ser exportadas antes do comando): `SOLR_HOME` (padrão `$VUFIND_HOME/solr/vufind`), `SOLR_LOGS_DIR` (padrão `$SOLR_HOME/logs`), `SOLR_BIN`, `SOLR_PORT` (padrão `8983`), `SOLR_HEAP`, `SOLR_ADDITIONAL_START_OPTIONS`, `SOLR_ADDITIONAL_JVM_OPTIONS`, `JAVA_HOME`.

Se `./solr.sh` não executar: confirme que o usuário é o dono do projeto, que as variáveis de ambiente estão carregadas (`source /etc/profile.d/vufind.sh`) e que há permissão de execução (`chmod +x solr.sh`).

### 3.3 Serviço `systemd` para o Solr

Crie `/etc/systemd/system/vufind.service` (adaptado do livro, §5.1.2; o arquivo original omitia a seção `[Unit]` e usava a porta/PID do VuFind 5):

```ini
[Unit]
Description=VuFind Solr
After=network.target apache2.service

[Service]
Type=forking
User=SEU_USUARIO
Environment=VUFIND_HOME=/usr/local/vufind
Environment=VUFIND_LOCAL_DIR=/usr/local/vufind/local
Environment=JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
ExecStart=/bin/sh -l -c '/usr/local/vufind/solr.sh start'
ExecStop=/bin/sh -l -c '/usr/local/vufind/solr.sh stop'
SuccessExitStatus=0 143
LimitNOFILE=65000
LimitNPROC=65000

[Install]
WantedBy=multi-user.target
```

> `User=` deve ser o usuário no qual o VuFind foi implantado. Dependendo do script, o Solr se destaca do processo e `Type=forking` pode exigir `PIDFile=` — o build usa o arquivo `local/solr-<porta>.pid` (`build.xml`); ajuste conforme o que o seu `solr.sh` gerar e teste com `systemctl status`.

```bash
sudo systemctl daemon-reload
sudo systemctl enable vufind
sudo systemctl start vufind
sudo systemctl status vufind
sudo systemctl stop vufind
```

### 3.4 Ajustes de PHP (`php.ini` ou `httpd-vufind.conf`)

| Diretiva | Recomendação |
|---|---|
| `memory_limit` | `512M` (hierarquias e buscas pesadas consomem mais) |
| `session.use_strict_mode` | `1` (segurança de sessão) |
| `session.gc_divisor` | `10000` em alta demanda |
| `expose_php` | `Off` |
| `max_input_vars` | aumentar se usuários tiverem muitos itens (ex.: "Renew All") |
| `error_log` | caminho dedicado, p.ex. `/var/log/vufind/php_errors.log` |

---

## 4. Alterando a porta do Solr

O livro (§5.3) cita edições em linhas específicas — **não use números de linha**, pois mudaram. No VuFind ≥ 3, a porta é a variável `SOLR_PORT` e a URL fica em `[Index] url`.

```bash
./solr.sh stop
fuser 8081/tcp                        # verificar se a porta está livre
export SOLR_PORT=8081                 # ou edite o valor padrão em solr.sh (SOLR_PORT="8983")
```

Edite `local/config/vufind/config.ini`:

```ini
[Index]
url = http://localhost:8081/solr
```

E `local/import/import.properties` (usado por SolrMarc):

```properties
solr.hosturl = http://localhost:8081/solr/biblio/update
```

```bash
./solr.sh start
```

Para instalar com a porta já definida: `php install.php --solr-port=8081`.

---

## 5. Automação (cron)

Objetivos (livro §5.1.1): atualizar o índice com registros novos/alterados, remover deletados, otimizar o Solr, fazer backup do banco e reiniciar o Solr periodicamente.

Edite o crontab **do usuário dono do VuFind** (evite root para não gerar arquivos com dono errado):

```bash
crontab -e
```

```cron
# Variáveis para todos os jobs
VUFIND_HOME=/usr/local/vufind
VUFIND_LOCAL_DIR=/usr/local/vufind/local
JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
PATH=/usr/local/bin:/usr/bin:/bin

# 00:00 — coleta OAI-PMH de TODAS as fontes definidas em oai.ini
0 0 * * *  cd $VUFIND_HOME/harvest && php harvest_oai.php >> /var/log/vufind/harvest.log 2>&1

# 01:00 — importa o XML coletado de cada fonte (um comando por fonte/properties)
0 1 * * *  cd $VUFIND_HOME/harvest && sh batch-import-xsl.sh DSPACE dspace.properties >> /var/log/vufind/import-dspace.log 2>&1
15 1 * * * cd $VUFIND_HOME/harvest && sh batch-import-xsl.sh OJS    ojs.properties    >> /var/log/vufind/import-ojs.log 2>&1
30 1 * * * cd $VUFIND_HOME/harvest && sh batch-import-xsl.sh OMEKA  omeka.properties  >> /var/log/vufind/import-omeka.log 2>&1

# 02:00 — reinicia o Solr (precaução contra instabilidade)
0 2 * * *  $VUFIND_HOME/solr.sh restart

# 03:00 — otimiza o índice (opcional: batch-import-xsl.sh já otimiza; ver nota)
0 3 * * *  php $VUFIND_HOME/util/optimize.php

# 03:30 — reconstrói o AlphaBrowse (se usado)
30 3 * * * $VUFIND_HOME/index-alphabetic-browse.sh >> /var/log/vufind/browse.log 2>&1

# 04:00 — backup do banco
0 4 * * *  mysqldump -u USUARIO_BD -p'SENHA_BD' NOME_BD > /var/backups/vufind-$(date +\%F).sql

# 04:30 — limpeza de sessões e buscas expiradas
30 4 * * * php $VUFIND_HOME/util/expire_sessions.php
45 4 * * * php $VUFIND_HOME/util/expire_searches.php
```

Pontos de atenção:

- Crie o diretório de log antes: `sudo mkdir -p /var/log/vufind && sudo chown $USER /var/log/vufind`.
- **Erros do livro corrigidos:** o script é `util/optimize.php` (o livro escreve `utils/` em um trecho), e `batch-import-xsl.sh` recebe o **nome da subpasta** de `harvest/` (`DSPACE`) ou, como o livro mostra, um caminho relativo (`../local/harvest/DSPACE`); o *properties* é localizado em `import/` ou `local/import/`.
- `batch-import-xsl.sh` já executa `optimize` ao final de cada lote; use `-s` para pular (`sh batch-import-xsl.sh -s DSPACE dspace.properties`) quando importar várias fontes em sequência e otimizar uma só vez.
- Após importações, execute `index-alphabetic-browse.sh` se o AlphaBrowse estiver habilitado (ver [development.md](development.md)).
- Registros **excluídos** na origem: o harvester registra deleções em `harvest/<SECAO>/*.delete`; use `batch-delete.sh <SECAO>` para removê-las do índice.
- Para o contexto ENAP do livro (§6.7): rotinas diárias de coleta (00:00) e importação (01:00), sempre com o **mesmo usuário** que implantou o VuFind para evitar erros de permissão.

---

## 6. Primeira coleta e importação (fumaça)

```bash
cd $VUFIND_HOME/harvest
cp oai.ini $VUFIND_LOCAL_DIR/harvest/oai.ini    # edite lá (ver integration.md)
php harvest_oai.php OJS                         # coleta → local/harvest/OJS/*.xml
cd ../import
php import-xsl.php --test-only ../local/harvest/OJS/<arquivo>.xml ojs.properties   # só visualiza
cd ../harvest
sh batch-import-xsl.sh OJS ojs.properties       # indexa no Solr
```

Verifique em `http://localhost:8983/solr/#/biblio/query` ou na própria interface do VuFind. Detalhes completos em [integration.md](integration.md).
