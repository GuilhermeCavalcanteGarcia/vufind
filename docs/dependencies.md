# Dependências e Requisitos Técnicos

> Fontes: `composer.json`, `build.xml` e `solr.sh` deste repositório (VuFind **11.1.0**) e Quadro 2.1 de `doc-vufinda.pdf` (requisitos do VuFind 1.x–5.x).

Ver também: [architecture.md](architecture.md) · [execution.md](execution.md) · [integration.md](integration.md)

---

## 1. Stack tecnológica

### 1.1 Versões deste repositório (VuFind 11.1.0)

| Componente | Requisito | Origem |
|---|---|---|
| **PHP** | `>= 8.2` | `composer.json` (`require.php`, `config.platform.php = 8.2`) |
| **Apache Solr** | **9.8.1** (baixado automaticamente) | `build.xml` (`solr_version`) |
| **Java (JDK/JRE)** | 17+ (exigência do Solr 9) | requisito do Solr 9.x |
| **Servidor web** | Apache HTTPD 2.4 com `mod_rewrite` (também funciona com nginx/php-fpm, mas o projeto gera `httpd-vufind.conf` para Apache) | `config/vufind/httpd-vufind.conf` |
| **Banco de dados** | MySQL, MariaDB ou PostgreSQL (também Oracle via `oci8`) | `config.ini [Database]` |
| **Composer** | 2.x | instalação das libs PHP |
| **Node.js / npm** | apenas para compilar CSS/JS/lint em desenvolvimento | `package.json`, `util/build-css.js` |

> Confirme versões mínimas de MySQL/PostgreSQL na documentação oficial da versão instalada — o código não fixa um mínimo explícito além do que o Doctrine/ORM exige.

### 1.2 Histórico de requisitos (Quadro 2.1 do livro)

| VuFind | Apache | PHP | MySQL | Java |
|---|---|---|---|---|
| 1.x | 2.2.12+ | 5.2.x | 4.1+ | 1.5+ |
| 2.0–2.3.1 | 2.2.12+ | 5.2.x | 5.1.10+ | 1.7+ |
| 2.4–3.1.x | 2.2.12+ | 5.4+ | 5.1.10+ | 1.7+ |
| 4.x | 2.2.12+ | 5.6+ | 5.5+ | 1.8+ |
| 5.0+ | 2.2.12+ | 7.0.8+ | 5.5+ | 1.8+ |

Esses números valem **apenas** para as versões antigas. Para o 11.1.0 use a tabela 1.1.

### 1.3 Sistemas operacionais

Linux Debian/Ubuntu (focos do livro e deste guia), mas o VuFind também roda em outras distribuições, Windows (`*.bat` presentes na raiz) e macOS. O livro testou Debian 8/9 e Ubuntu 16; para o 11.1 use LTS recentes.

---

## 2. Extensões PHP

### 2.1 Lista do livro (§2.2, passo 7)

```bash
sudo apt-get -y install libapache2-mod-php php-mbstring php-pear php php-dev \
    php-gd php-intl php-json php-ldap php-mysql php-xml php-soap
```

| Pacote | Uso |
|---|---|
| `libapache2-mod-php` | Integração PHP ↔ Apache |
| `php-mbstring` | Manipulação de texto multibyte/UTF-8 (indispensável) |
| `php-intl` | Normalização Unicode, formatação locale (indispensável) |
| `php-xml` | DOM/SimpleXML/XMLWriter — leitura de OAI-PMH e MARCXML |
| `php-gd` | Imagens (capas, miniaturas, QR codes) |
| `php-json` | JSON (embutido no PHP 8, pacote existe como meta) |
| `php-ldap` | Autenticação LDAP |
| `php-mysql` | Driver MySQL/MariaDB (`pdo_mysql`/`mysqli`); use `php-pgsql` para PostgreSQL |
| `php-soap` | Integrações SOAP (alguns ILS/serviços) — `ext-soap` consta em `provide` no `composer.json` |
| `php-pear`, `php-dev` | PEAR e cabeçalhos para extensões PECL |

### 2.2 Extensões adicionais recomendadas para a versão atual

| Pacote | Por que |
|---|---|
| **`php-xsl`** | **Obrigatória para o pipeline XSLT** (`import-xsl.php`, classe `XSLTProcessor`). Não aparece na lista do livro. |
| `php-curl` | Requisições HTTP (harvest com Laminas HTTP/Guzzle; muitos serviços externos) |
| `php-zip` | Composer e alguns utilitários |
| `php-sodium` | Criptografia (`ext-sodium` em `provide`; embutido no PHP moderno) |
| `php-memcached` | Opcional: cache/sessões em Memcached (`ext-memcached` em `provide`) |
| `php-pgsql` | Se usar PostgreSQL |
| `php-oci8` | Se usar Oracle (`ext-oci8` em `provide`) |
| `php-apcu`/`opcache` | Desempenho em produção |

Verificação:

```bash
php -m | grep -Ei "mbstring|intl|xml|xsl|gd|curl|soap|ldap|mysql|pgsql|sodium"
php -v        # >= 8.2
```

---

## 3. Dependências PHP (Composer)

Declaradas em `composer.json` (resumo por categoria):

| Categoria | Pacotes principais |
|---|---|
| Framework | `laminas/laminas-mvc`, `laminas-modulemanager`, `laminas-eventmanager`, `laminas-http`, `laminas-form`, `laminas-i18n`, `laminas-feed`, `laminas-paginator`, `laminas-cache` (+ adaptadores filesystem/memcached/memory/blackhole) |
| Persistência | `doctrine/orm` (^2.20), `doctrine/doctrine-orm-module` |
| HTTP/Clientes | `guzzlehttp/guzzle`, `laminas/laminas-diactoros`, `laminas-psr7bridge` |
| Segurança | `firebase/php-jwt`, `ezyang/htmlpurifier`, `league/oauth1-client`, `league/oauth2-client`, `league/oauth2-server`, `laminas-captcha`, `laminas-recaptcha` |
| ILS / integrações | `cap60552/php-sip2` (SIP2), `colinmollenhour/credis` (Redis) |
| Utilidades | `league/commonmark`, `endroid/qr-code`, `browscap/browscap-php`, `jaybizzle/crawler-detect`, `ahand/mobileesp`, `composer/semver`, `pear/archive_tar` |
| CLI | `symfony/console` (base dos comandos `harvest`, `import`, `generate`...) |
| Build/QA (dev) | `phing/phing`, `phpunit/phpunit`, `friendsofphp/php-cs-fixer` |

```bash
composer install                  # instala tudo + dispara phing installsolr / installswaggerui
composer install --no-dev         # produção (sem ferramentas de teste)
composer show                     # lista versões instaladas
```

Hooks do Composer (`post-install-cmd`/`post-update-cmd`): `phing installsolr installswaggerui` — baixam o Solr 9.8.1 de `archive.apache.org` para `solr/vendor/` e instalam a Swagger UI. Requer acesso à internet na primeira instalação.

---

## 4. Ferramentas externas e utilitários

| Ferramenta | Função | Observações |
|---|---|---|
| **SolrMarc** | Indexa MARC21/MARCXML no Solr | JAR em `import/` (livro: `solrmarc_core_3.5.jar`); configurado por `import.properties` e `marc*.properties`; scripts BeanShell em `import/index_scripts/`, código Java em `import/index_java/` |
| **AlphaBrowse** | Navegação alfabética (autores/títulos/assuntos) | `import/browse-indexing.jar` + `index-alphabetic-browse.sh`; gera `.db` SQLite (requer `sqlite3` embutido via JDBC) |
| `wget` / `curl` | Download de pacotes/releases, teste de endpoints OAI-PMH | `sudo apt-get install wget curl` |
| `dpkg` / `apt-get` | Instalação do `.deb` | `dpkg -i`, `apt-get install -f` |
| `xmllint` (`libxml2-utils`) | Validar XML coletado/respostas OAI | útil em [debugging.md](debugging.md) |
| `xsltproc` | Testar XSLT fora do VuFind (apenas XSLT 1.0) | opcional |
| `mysqldump`/`pg_dump` | Backup do banco | usado no cron |
| `fuser`/`ss`/`lsof` | Diagnóstico de portas | conflito de porta do Solr |
| `jq` | Inspeção de respostas JSON do Solr | opcional |
| **Apache Tika / Aperture** | Extração de texto completo | usados por `harvestWithTika`/`harvestWithAperture` em `XSLT/Import/VuFind.php`; opcionais |
| Node.js/npm + `eslint` | Lint/compilação de JS e CSS (desenvolvimento) | `package.json`, `eslint.config.mjs` |
| Phing | Tarefas de build/QA | `build.xml` (`phing qa-console`, `phing installsolr`) |
| Vagrant | Ambiente de desenvolvimento reproduzível | `Vagrantfile` |

### Bibliotecas auxiliares presentes na base de código

- `module/VuFind/src/VuFind/XSLT/Import/VuFind.php` — funções PHP chamáveis do XSLT: `mapString`, `stripArticles`, `stripAccents`, `stripPunctuation`, `removeOuterBrackets`, `titleSortLower`, `extractEarliestYear`, `extractBestDateOrRange`, `invertName(s)`, `explode`/`implode`, `xmlAsText`, `harvestTextFile`, `harvestWithTika`, etc.
- Classes complementares carregáveis via `custom_class[]` nos `.properties`: `VuFindGeo` (coordenadas) e `VuFindWorkKeys` (chaves de obra para de-duplicação).
- `import/translation_maps/` — mapas `chave = valor` (idioma, país, formatos, números de chamada) usados por SolrMarc e `VuFind::mapString`.

---

## 5. Requisitos de rede e recursos

- **Saída HTTP(S)** do servidor para as URLs OAI-PMH das fontes (DSpace, OJS, Omeka, Koha). Em ambiente com proxy, use `proxy_host`/`proxy_port`/... no `oai.ini` (ver [integration.md](integration.md)).
- **Portas**: 80/443 (Apache), 8983 (Solr — não exponha publicamente), 3306/5432 (banco).
- **Memória**: reserve heap para o Solr (`SOLR_HEAP`, padrão definido em `solr.sh`) e `memory_limit` do PHP de pelo menos 512M.
- **Disco**: o índice (`solr/vufind/biblio/index`) cresce com `fullrecord`; o diretório `local/harvest/` guarda um XML por registro (milhares de arquivos pequenos) e `processed/` mantém cópias após a importação.

---

## 6. Checklist de verificação do ambiente

```bash
php -v                                       # >= 8.2
php -m | grep -Ei "xsl|intl|mbstring|xml"
java -version                                # >= 17
apache2ctl -M | grep rewrite                 # rewrite_module
mysql --version
composer --version
ls solr/vendor/bin/solr                      # Solr baixado
curl -s http://localhost:8983/solr/admin/cores?action=STATUS | head   # Solr ativo
```
