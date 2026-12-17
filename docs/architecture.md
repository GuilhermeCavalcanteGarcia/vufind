# Arquitetura do Projeto

> Documentação técnica do VuFind usado como **camada de descoberta e unificação de buscas** sobre fontes heterogêneas de bibliotecas (DSpace, OJS, Omeka, Koha etc.).
> Base teórica: *VuFind: uma ferramenta para recuperação da informação* (IBICT, 2019 — `doc-vufinda.pdf`). Base de código analisada: VuFind **11.1.0** (`build.xml`).

> **Nota sobre versões.** O livro foi escrito para o VuFind 5.x. Este repositório está na versão 11.1.0: o conceito (harvest OAI-PMH → XSLT/SolrMarc → Solr → interface) permanece idêntico, mas caminhos, versões de dependências e temas mudaram. Onde houver divergência, este documento segue o **código atual** e sinaliza a diferença.

Índice dos demais documentos: [execution.md](execution.md) · [dependencies.md](dependencies.md) · [integration.md](integration.md) · [debugging.md](debugging.md) · [development.md](development.md)

---

## 1. Visão geral

O VuFind é um sistema de **Descoberta e Entrega (SDE)** de código aberto, criado na Falvey Memorial Library (Universidade Villanova, EUA). Ele não armazena os acervos originais: ele **coleta metadados** das aplicações-fonte, **normaliza** e **indexa** tudo em um único índice Apache Solr, oferecendo uma única caixa de busca com navegação facetada.

Objetivo deste repositório: servir de portal único de busca sobre sistemas independentes, todos expostos via **OAI-PMH** (ou MARC exportado):

```
 ┌────────┐ ┌───────┐ ┌────────┐ ┌──────┐
 │ DSpace │ │  OJS  │ │ Omeka  │ │ Koha │   ← Provedores de Dados (OAI-PMH)
 └───┬────┘ └───┬───┘ └───┬────┘ └──┬───┘
     │ oai_dc   │ oai_dc  │ oai_dc  │ marcxml
     ▼          ▼         ▼         ▼
 ┌──────────────────────────────────────────┐
 │ harvest/harvest_oai.php  (Provedor de    │   grava XML em local/harvest/<SECAO>/
 │ Serviços / harvester)                    │
 └──────────────────┬───────────────────────┘
                    ▼
 ┌──────────────────────────────────────────┐
 │ harvest/batch-import-xsl.sh              │   XSLT + .properties  (oai_dc, DIM…)
 │ import-marc.sh / SolrMarc                │   marc.properties     (MARC21/MARCXML)
 └──────────────────┬───────────────────────┘
                    ▼
 ┌──────────────────────────────────────────┐
 │ Apache Solr  (core "biblio")  :8983      │
 └──────────────────┬───────────────────────┘
                    ▼
 ┌──────────────────────────────────────────┐        ┌──────────────────┐
 │ VuFind web (PHP / Laminas MVC / Apache)  │ ◄────► │ MySQL / PostgreSQL│
 │ Bootstrap 5 · temas · record drivers     │        │ usuários, tags,  │
 └──────────────────────────────────────────┘        │ favoritos, buscas│
                                                     └──────────────────┘
```

---

## 2. Árvore de diretórios

Raiz do projeto: `/home/guilherme-cavalcante-garcia/ibict/integracao-bibliotecas/vufind` (em produção, normalmente `/usr/local/vufind`, referido pelo livro como `VUFIND_HOME`).

```
vufind/
├── build.xml               # Build Phing; contém a versão (11.1.0) e solr_version (9.8.1)
├── composer.json / .lock   # Dependências PHP (requer PHP >= 8.2)
├── install.php             # Instalador: gera local/, httpd-vufind.conf, multisite
├── solr.sh / solr.bat      # Inicia/para o Solr empacotado
├── import-marc.sh          # Importa arquivo MARC (SolrMarc)
├── import-marc-auth.sh     # Importa registros de autoridade
├── index-alphabetic-browse.sh  # Gera bancos SQLite do AlphaBrowse
├── config/vufind/          # Configurações PADRÃO (*.ini, *.yaml) — não editar
├── local/                  # Configurações e customizações DA INSTALAÇÃO (editar aqui)
│   ├── config/vufind/      #   cópias/overrides de *.ini e *.yaml
│   ├── harvest/            #   XML coletado via OAI-PMH, 1 subdiretório por seção
│   ├── cache/              #   cache (precisa ser gravável pelo Apache)
│   └── DirLocations.ini.dist  # Herança entre diretórios locais (Parent_Dir)
├── harvest/                # Scripts e oai.ini do harvester
│   ├── harvest_oai.php     #   coleta OAI-PMH
│   ├── oai.ini             #   definição das fontes (todas comentadas por padrão)
│   ├── batch-import-xsl.sh #   importa lote de XML via XSLT
│   ├── batch-import-marc.sh / batch-delete.sh / merge-marc.php
├── import/                 # Pipeline de indexação
│   ├── import-xsl.php      #   importador XSLT (aceita --test-only)
│   ├── *.properties        #   dspace, ojs, doaj, ndltd, nlm_ojs, intech, gsdl, raw...
│   ├── xsl/                #   folhas XSLT (dspace.xsl, ojs.xsl, dspace-dim.xsl...)
│   ├── marc.properties     #   mapeamento MARC → campos Solr
│   ├── marc_local.properties  # overrides MARC locais
│   ├── import.properties   #   core Solr alvo e URL de atualização
│   ├── translation_maps/   #   mapas de tradução de códigos (idioma, formato...)
│   ├── index_java/ index_scripts/ lib/ lib_local/ *.jar  # SolrMarc e scripts BeanShell
├── module/                 # Código PHP (módulos Laminas)
│   ├── VuFind/             #   núcleo (Controller, RecordDriver, Search, ILS, Db...)
│   ├── VuFindSearch/       #   abstração de backends de busca (Solr, EDS, Primo...)
│   ├── VuFindConsole/      #   comandos CLI (harvest, import, install, generate...)
│   ├── VuFindAdmin/        #   interface administrativa
│   ├── VuFindApi/          #   API REST (Swagger/OpenAPI)
│   ├── VuFindTheme/        #   engine de temas
│   ├── VuFindDevTools/     #   ferramentas de desenvolvimento
│   └── VuFindLocalTemplate/#   modelo de módulo local (copiado por install.php)
├── themes/                 # root, bootstrap5, sandal5, local_theme_example, local_mixin_example
├── solr/
│   ├── vufind/             #   solr home: cores biblio, authority, reserves, website
│   │   └── biblio/conf/    #     schema.xml, solrconfig.xml, synonyms, stopwords...
│   └── vendor/             #   binários do Solr (baixados pelo Composer/Phing)
├── languages/              # Arquivos de tradução (.ini)
├── util/                   # Scripts de manutenção (optimize.php, commit.php, deletes.php,
│                           #   expire_searches.php, expire_sessions.php, sitemap.php...)
├── public/                 # Document root web (index.php)
├── tests/ + module/*/tests # Testes (PHPUnit, Phing QA)
├── packages/DEBIAN         # Metadados para empacotamento .deb
└── docs/                   # Esta documentação
```

### Papel de cada diretório (resumo)

| Diretório | Papel | Editar? |
|---|---|---|
| `config/vufind/` | Defaults de toda a configuração | **Não** — copie para `local/` |
| `local/config/vufind/` | Overrides da instalação | **Sim** |
| `local/harvest/` | Saída do harvester (XML por seção) | Gerado |
| `harvest/` | Scripts + `oai.ini` | `oai.ini` sim (ou copie para `local/harvest/oai.ini`) |
| `import/` | Pipeline de transformação | Prefira overrides em `local/import/` |
| `module/` | Código-fonte PHP do núcleo | **Não** — use módulo local |
| `themes/` | Temas do núcleo | **Não** — use `local/themes/` ou novo tema |
| `solr/vufind/biblio/conf/` | Schema e config do índice | Sim, ao criar campos novos |

---

## 3. Componentes centrais

### 3.1 Interface web (PHP / Laminas / Bootstrap)

- Aplicação **Laminas MVC** (sucessor do Zend Framework 2). Ponto de entrada: `public/index.php`; roteamento e módulos em `module/*/config/module.config.php`.
- `module/VuFind/src/VuFind/Controller/` contém os controllers (Search, Record, MyResearch, AJAX, Collection, AlphaBrowse...).
- **Record drivers** (`module/VuFind/src/VuFind/RecordDriver/`) representam cada registro conforme o campo Solr `record_format`: `SolrMarc` (MARC), `SolrDefault` (genérico/XSLT — ex.: `dspace`, `ojs`), `SolrAuthMarc`, `EDS`, `Primo`, `Summon`, etc. É o `record_format` gravado pelo XSLT que decide qual driver e quais templates exibem o item.
- Templates `.phtml` e CSS/JS ficam em `themes/`. O livro cita Bootstrap 3 (`bootstrap3`, `bootprint3`, `sandal`); o código atual usa **Bootstrap 5** (`bootstrap5`, `sandal5`). O tema padrão é definido em `[Site] theme` no `config.ini` (`sandal5` por padrão).
- Linguagem/i18n: `languages/*.ini`, tradução em runtime via Laminas I18n.

### 3.2 Banco relacional (MySQL/MariaDB ou PostgreSQL)

Armazena **somente dados do usuário e do sistema**, nunca os registros bibliográficos:

- contas de usuário, tags, favoritos/listas, buscas salvas, comentários, avaliações;
- sessões, cache de resolução, tabelas de log (`log_table`), `audit_event`, etc.

ORM: Doctrine ORM (`doctrine/orm`, `doctrine-orm-module`). Conexão configurada em `[Database] database = mysql://usuario:senha@host/banco` no `config.ini`. Drivers aceitos: `mysql`, `mariadb`, `pgsql`, `oci8`. O assistente `/Install/Home` cria o banco e o usuário usando as credenciais de root.

### 3.3 Apache Solr (mecanismo de busca)

- Contém **todos os registros pesquisáveis**. Core padrão: `biblio` (`[Index] default_core`); há também `authority`, `reserves` e `website`.
- Definição de campos: `solr/vufind/biblio/conf/schema.xml`; comportamento de consulta: `solrconfig.xml`.
- Cada campo padrão (`title`, `author`, `topic`, `format`, `publishDate`, `url`, `collection`, `institution`, `language`...) já existe no schema — por isso XSLTs só precisam preenchê-los.
- A busca é montada a partir de `searchspecs.yaml` (campos, pesos, handler `edismax`).
- Solr é iniciado por `solr.sh` (porta padrão **8983**, `SOLR_PORT`), em modo *user-managed* (não-SolrCloud).

### 3.4 Fluxo de uma busca

1. Usuário digita na caixa → `Search/Results?lookfor=...&type=...`.
2. Controller + `VuFindSearch` traduzem para consulta Solr conforme `searchspecs.yaml` e `searches.ini`.
3. Solr devolve documentos e facetas (`facets.ini`).
4. O record driver correspondente a cada `record_format` renderiza o resultado; o campo `fullrecord` guarda o registro bruto para a página de detalhe.
5. Dados do usuário (favoritos, tags) são lidos/gravados no banco relacional.

---

## 4. Instâncias múltiplas e herança de configuração

O VuFind separa **código** (`VUFIND_HOME`) de **configuração local** (`VUFIND_LOCAL_DIR`). Uma mesma instalação de código pode servir várias instâncias, cada uma com seu diretório local.

### 4.1 Variáveis de ambiente relevantes

| Variável | Função |
|---|---|
| `VUFIND_HOME` | Raiz do código (scripts a deduzem automaticamente se vazia) |
| `VUFIND_LOCAL_DIR` | Diretório local da instância (`local/` por padrão); definido via `SetEnv` em `httpd-vufind.conf` e necessário também em scripts CLI/cron |
| `VUFIND_CACHE_DIR` | Cache em local alternativo (um por instância) |
| `VUFIND_LOCAL_MODULES` | Módulos PHP locais a carregar (separados por vírgula) |
| `VUFIND_APPLICATION_PATH` | Força a raiz da aplicação (ex.: symlinks) |

> **Atenção (cron/CLI):** para indexar em instância/core diferente, `VUFIND_LOCAL_DIR` precisa estar exportada no ambiente do script (o livro, §2.5.3, destaca isso para as rotinas de importação).

### 4.2 Criando uma instância

```bash
php install.php --multisite          # modo interativo
```

O instalador pergunta: diretório local, nome do módulo PHP (opcional), *base path* na URL e o tipo de vhost (**1) Directory-based** ou **2) Host-based**). Opções não interativas: `--use-defaults`, `--overridedir`, `--module-name`, `--basepath`, `--multisite`, `--hostname`, `--solr-port`, `--non-interactive`, `--skip-backups`, `--no-apache-help`.

Perguntas de projeto antes de criar uma instância (livro, §2.5):

- **Banco**: compartilhar usuários/tags com outras instâncias ou ter banco próprio? (Para reaproveitar, edite `[Database]` no `config.ini`; a interface web não aceita apontar para um banco já existente.)
- **Core Solr**: mesma base de registros ou uma separada? (Separada exige copiar `solr/vufind/biblio` para um novo core e ajustar `core.properties`, `default_core` em `[Index]` e `solr.core.name` em `import.properties`.)
- **Vhost**: diretório (`/instancia`) ou nome de host.

### 4.3 Herança

- **Entre arquivos `.ini`:** a seção `[Parent_Config]` permite que um `.ini` local herde de outro arquivo, sobrescrevendo apenas o que mudar. Suportado em todos os `.ini`.
  ```ini
  [Parent_Config]
  path = /usr/local/vufind/base/config/vufind/config.ini
  relative_path = false
  ```
- **Entre diretórios locais:** `local/DirLocations.ini.dist` (copiar para `DirLocations.ini`) define `[Parent_Dir] path = ...`; arquivos não encontrados no local são procurados no diretório pai.
- **Entre temas:** `themes/<tema>/theme.config.php` declara `'extends' => 'bootstrap5'`; temas filhos só contêm o que difere. *Mixins* (`local_mixin_example`) permitem compor customizações.
- **Entre módulos:** módulo PHP local (`VuFindLocalTemplate`) estende/sobrescreve serviços do núcleo.

### 4.4 Resolução de arquivos de configuração

Para qualquer `config/vufind/X.ini`, o VuFind procura primeiro em `local/config/vufind/X.ini`, depois nos diretórios-pai e, por fim, no padrão. Arquivos de importação (`marc.properties`, `*.properties`, `xsl/*.xsl`) seguem a mesma lógica com `local/import/`.

---

## 5. Onde cada decisão do projeto vive

| Preocupação | Arquivo |
|---|---|
| URL pública, tema, idioma, banco, Solr, logs | `local/config/vufind/config.ini` |
| Facetas | `local/config/vufind/facets.ini` |
| Tipos de busca (rótulos) | `local/config/vufind/searches.ini` |
| Campos/pesos de busca | `local/config/vufind/searchspecs.yaml` |
| Fontes OAI-PMH | `harvest/oai.ini` (ou `local/harvest/oai.ini`) |
| Normalização por fonte | `import/<fonte>.properties` + `import/xsl/<fonte>.xsl` |
| Mapeamento MARC | `local/import/marc_local.properties` / `marc.properties` |
| Schema do índice | `solr/vufind/biblio/conf/schema.xml` |
| Driver de ILS | `local/config/vufind/config.ini [Catalog]` + `Koha*.ini`, `NoILS.ini` etc. |
