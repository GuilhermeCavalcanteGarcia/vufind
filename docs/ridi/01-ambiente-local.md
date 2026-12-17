# 1. Ambiente local

## 1.1 Por que Docker

A máquina de desenvolvimento (Ubuntu 24.04) não atendia aos requisitos do VuFind 11.1:

| Requisito | Situação na máquina | Consequência |
| --- | --- | --- |
| PHP ≥ 8.2 (`composer.json`) | PHP padrão 7.4; o `php8.2` instalado não tem `intl`, `xsl`, `curl`, `mbstring`, `pdo_mysql`, `gd`… | Não roda; instalar extensões exige `sudo` |
| Java (Solr e SolrMarc) | Ausente | Solr não sobe; importação MARC impossível |
| MySQL/MariaDB ou PostgreSQL | Ausente | Sem banco para usuários, listas, change tracking |
| Portas | 80 (Apache do host) e 8080 (outro projeto) ocupadas | Usar portas alternativas |

Optou-se por **Docker Compose com o repositório montado como volume**: o código continua sendo editado no host, os serviços rodam em contêineres, e o mesmo arranjo serve de ponto de partida para conversar com a equipe de deploy.

## 1.2 Serviços

| Serviço | Imagem | Porta no host | Observações |
| --- | --- | --- | --- |
| `web` | `docker/web/Dockerfile` (php:8.2-apache) | **8090** | Extensões `intl xsl zip gd pdo_mysql mysqli soap`; Java (para SolrMarc); Composer; Apache roda com UID/GID 1000 (mesmo do usuário do host) |
| `db` | `mariadb:11` | 13306 | Banco `vufind`, usuário/senha `vufind`/`vufind` (root: `root`) — **somente desenvolvimento** |
| `solr` | `solr:9.8.1` (mesma versão do `build.xml`) | 8983 | `SOLR_HOME=/usr/local/vufind/solr/vufind`, cores `biblio`, `authority`, `reserves`, `website` |

O repositório é montado em `/usr/local/vufind` nos contêineres `web` e `solr` — o caminho padrão do VuFind, para que `httpd-vufind.conf` e os scripts funcionem sem ajustes. O VuFind roda em modo `development` (`SetEnv VUFIND_ENV development` em `docker/web/vufind-apache.conf`), que mostra erros detalhados.

## 1.3 Problemas encontrados na subida e soluções

| Problema | Causa | Solução |
| --- | --- | --- |
| `composer install` travado por mais de 10 min | O script pós-instalação (`phing installsolr`) baixa o Solr (~250 MB) de `archive.apache.org`, muito lento | Download interrompido; a distribuição do Solr foi **copiada do contêiner** para `solr/vendor/` (`docker compose cp solr:/opt/solr/. solr/vendor/`) e marcada com `solr/vendor/.installedVersion = 9.8.1` para o phing não baixar de novo |
| Solr não sobe: `Cannot write to /var/solr as 1000:1000` | Contêiner rodando com o UID do host para poder escrever o índice no volume; `/var/solr` pertence a `solr:root` | `group_add: ["0"]` no serviço (diretório é gravável pelo grupo root) |
| Core `biblio` não carrega: `<lib/> usage is disabled on this Solr node` | Solr 9.8 desativa diretivas `<lib>` por padrão; o `solrconfig.xml` do `biblio` as usa (marc4j, browse-handler). O `solr.sh` do VuFind passa `-Dsolr.config.lib.enabled=true` | `SOLR_CONFIG_LIB_ENABLED: "true"` + `SOLR_MODULES: analysis-extras` no compose |
| Importação MARC sem efeito | SolrMarc precisa dos JARs do SolrJ (`solr/vendor`) e o `import.properties` aponta para `localhost:8983` (dentro do contêiner `web`, o Solr é `solr:8983`) | `solr/vendor` copiado (acima) e `local/import/import.properties` com `solr.hosturl = http://solr:8983/solr/biblio/update` |

Consequência prática: **os scripts de importação devem ser executados dentro do contêiner `web`** (`docker compose exec -u www-data web ...`).

## 1.4 Instalação inicial (já executada; registro para reprodução)

```bash
docker compose up -d --build

# dependências PHP (o download do Solr pode ser interrompido; ver 1.3)
docker compose exec -u www-data -e COMPOSER_HOME=/tmp/composer web composer install
mkdir -p solr/vendor && docker compose cp solr:/opt/solr/. solr/vendor/ && echo -n 9.8.1 > solr/vendor/.installedVersion

# tabelas do banco (o banco e o usuário já são criados pela imagem do MariaDB)
docker compose exec -u www-data web php public/index.php install/database \
    vufind vufind vufind --dbHost=db --vufindHost=% --rootPass=root --steps=main
```

`local/config/vufind/config.ini` é uma cópia de `config/vufind/config.ini` com quatro alterações:

```ini
[Site]
url      = http://localhost:8090/vufind
language = pt-br
[Index]
url      = http://solr:8983/solr
[Database]
database = mysql://vufind:vufind@db/vufind
```

## 1.5 Comandos do dia a dia

```bash
docker compose up -d                       # subir
docker compose down                        # parar (dados do banco persistem no volume db-data)
docker compose ps                          # estado
docker compose logs -f solr                # logs do Solr (o log do Apache vai para "docker compose logs web")
docker compose exec -u www-data web bash   # shell para harvest/import
```

Verificações rápidas:

```bash
curl -s 'http://localhost:8983/solr/admin/cores?action=STATUS&wt=json'   # cores carregados
curl -s 'http://localhost:8983/solr/biblio/select?q=*:*&rows=0'          # total de documentos
```

Painel do Solr: `http://localhost:8983/solr/#/biblio/query`.

## 1.6 Limitações deste ambiente

- Senhas fixas e modo `development`: **não usar em produção**.
- O Swagger UI (`public/swagger-ui`) não foi instalado (fazia parte do mesmo script pós-instalação interrompido); só é necessário para documentar a API REST.
- O índice do Solr fica em `solr/vufind/*/index` dentro do repositório (ignorado pelo git).
