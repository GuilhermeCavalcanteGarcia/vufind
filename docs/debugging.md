# Depuração, Logs e Solução de Problemas

> Baseado nos Capítulos 3–5 de `doc-vufinda.pdf` e na inspeção do VuFind **11.1.0** (`solr.sh`, `config.ini`, `harvest/`, `import/`).

Ver também: [execution.md](execution.md) · [integration.md](integration.md) · [development.md](development.md)

---

## 1. Onde estão os logs

| Componente | Local típico (Ubuntu/Debian) | Observações |
|---|---|---|
| **Apache — erros** | `/var/log/apache2/error.log` | Erros de PHP aparecem aqui se `error_log` do PHP não estiver definido |
| **Apache — acessos** | `/var/log/apache2/access.log` | Veja 4xx/5xx por URL |
| **PHP** | valor de `error_log` no `php.ini` / `httpd-vufind.conf` (ex.: `/var/log/vufind/php_errors.log`); CLI usa `/etc/php/<v>/cli/php.ini` | CLI e Apache têm `php.ini` **diferentes** |
| **VuFind (aplicação)** | definido em `config.ini [Logging]` (`file = /var/log/vufind.log:alert,error,notice,debug`) | Pode ainda logar em banco (`database = log_table:...`), e-mail, Slack etc. |
| **Apache Solr** | `$SOLR_HOME/logs` = `solr/vufind/logs/` (`solr.log`, `solr_gc.log`); definido por `SOLR_LOGS_DIR` em `solr.sh` | Erros de indexação, schema, consultas inválidas |
| **Harvest** | `local/harvest/<SECAO>/` (`harvest.log` se `harvestedIdLog`, `bad.log` se `badXMLLog`) | Saída do console do `harvest_oai.php` também (use `verbose = true`) |
| **Importação XSLT** | stdout/stderr do `batch-import-xsl.sh` (redirecione no cron) | Linha `Successfully imported ...` = ok |
| **Cron** | `grep CRON /var/log/syslog` ou os arquivos redirecionados | Falhas de ambiente (variáveis, PATH) são comuns |
| **systemd** | `journalctl -u vufind -f` | Serviço do Solr |

### 1.1 Ativando o log do VuFind

```ini
; local/config/vufind/config.ini
[Logging]
file = /var/log/vufind/vufind.log:alert,error,notice,debug
; tudo exceto debug:
;file = /var/log/vufind/vufind.log:alert,error,notice,INFO
; níveis têm verbosidade 1–5, ex.: error-5
```

```bash
sudo mkdir -p /var/log/vufind && sudo touch /var/log/vufind/vufind.log
sudo chown www-data:www-data /var/log/vufind/vufind.log     # o Apache precisa gravar
```

### 1.2 Modo de depuração

- `config.ini [System] debug = false` → `true` exibe informações de depuração na tela (**só temporário**; nunca em produção). Há também o controle por parâmetro GET via `access.DebugMode` em `permissions.ini`.
- No Apache, a linha `SetEnv VUFIND_ENV development` (comentada em `httpd-vufind.conf`) liga o modo de desenvolvimento (mensagens de erro detalhadas).
- Após o assistente de instalação, defina `autoConfigure = false` (seção `[System]`) para fechar `/Install/Home`.

### 1.3 Interpretando mensagens frequentes

| Mensagem | Significado provável |
|---|---|
| `Connection refused` / `Solr unavailable` / `Error: Could not connect to Solr` | Solr parado ou porta/URL erradas em `[Index] url` |
| `HTTP 400 ... undefined field X` (solr.log) | Campo no XSLT/`marc.properties` **não existe** no `schema.xml` |
| `HTTP 500 ... multiple values encountered for non multiValued field` | O XSLT gera mais de um `<field>` para campo de valor único (ex.: `title`) — use `[1]` ou `position()=1` |
| `Class 'XSLTProcessor' not found` | Falta `php-xsl` |
| `Permission denied` em `local/cache/...` | Dono/permissão incorretos (ver §3.1) |
| `SQLSTATE[HY000] [1045] Access denied` | Credenciais de banco erradas em `[Database]` |
| `Invalid XML ... Char 0x0 out of allowed range` (harvest) | Habilite `sanitize = true` |
| `noRecordsMatch` / `badArgument` / `badResumptionToken` | Problema na requisição OAI-PMH (ver §2.1) |

---

## 2. Depurando coleta (OAI-PMH) e importação (XSLT)

### 2.1 Coleta não traz registros

```bash
# 1) O endpoint responde? Quais formatos/sets existem?
curl -sI "https://host/oai/request?verb=Identify" | head -1          # HTTP 200?
curl -s  "https://host/oai/request?verb=ListMetadataFormats" | xmllint --format -
curl -s  "https://host/oai/request?verb=ListSets" | xmllint --format -

# 2) Coleta com saída detalhada: em oai.ini, na seção:  verbose = true
cd $VUFIND_HOME/harvest && php harvest_oai.php SECAO

# 3) Limite para testar rápido: stopAfter = 20
```

Checklist:

- `metadataPrefix` **igual** ao devolvido por `ListMetadataFormats` (erro `cannotDisseminateFormat`).
- `set` existe em `ListSets` (erro `noRecordsMatch` se vazio).
- Coleta incremental sem novidades também resulta em "nenhum registro" — normal. Para recoletar tudo apague o arquivo de estado da seção em `local/harvest/<SECAO>/`.
- HTTPS com certificado problemático: `autosslca = true`, `sslcapath`/`sslcafile`; `sslverifypeer = false` só como diagnóstico.
- Proxy corporativo: `proxy_host`, `proxy_port`, `proxy_user`, `proxy_pass`.
- Resposta HTML (login, WAF) em vez de XML: confirme a URL OAI, `httpUser`/`httpPass` e User-Agent bloqueado.
- XML inválido: `sanitize = true` + `badXMLLog = bad.log` e compare.

### 2.2 Testando transformações XSLT: `--test-only`

Valida o XML **antes** de indexar em lote; imprime no terminal o XML Solr resultante e **não** atualiza o Solr.

```bash
cd $VUFIND_HOME/import
php import-xsl.php --test-only ../local/harvest/OJS/ojs-123.xml ojs.properties
```

- `<arquivo.xml>`: um registro coletado (caminho relativo a `import/` ou absoluto).
- `<properties>`: nome do `.properties` (busca em `local/import/` e `import/`).

O que verificar na saída:

1. Há um `<add><doc>...</doc></add>` completo? Saída vazia = o `match` do template não casou (namespace/envelope errado).
2. Campos obrigatórios presentes: `id`, `title`, `record_format`.
3. IDs sem barras nem prefixo `oai:` (resultado de `idSearch/idReplace`).
4. Campos multivalorados × únicos (ver §1.3).
5. Datas: `publishDate` com 4 dígitos.
6. Acentuação/UTF-8 preservada (`<xsl:output encoding="utf-8"/>`).

Para depurar o XSLT isoladamente (XSLT 1.0, sem funções PHP):

```bash
xsltproc import/xsl/ojs.xsl local/harvest/OJS/ojs-123.xml | xmllint --format -
xmllint --noout local/harvest/OJS/ojs-123.xml       # XML bem formado?
```

Dica: dentro do XSLT use `<xsl:message>` para imprimir valores, e `<xsl:comment>` para marcar blocos na saída.

### 2.3 Importação em lote falha / arquivos não movidos

- `batch-import-xsl.sh` só move o arquivo para `processed/` se `import-xsl.php` retornar 0. Arquivos que **permanecem** na pasta falharam: rode um deles com `import-xsl.php` manualmente e leia o erro.
- "Directory .../harvest/X does not exist!": o 1º argumento é o **nome da seção** (ou caminho); verifique `ls local/harvest`.
- Rodou como usuário diferente do dono do projeto → erro ao criar `processed/` ou escrever `local/cache`.
- Registros importados mas não aparecem na busca: o Solr não fez *commit* — rode `php util/commit.php` / `php util/optimize.php`, ou reinicie o Solr; confirme em `http://localhost:8983/solr/#/biblio/query` (`q=*:*`).
- Contagem rápida:
  ```bash
  curl -s "http://localhost:8983/solr/biblio/select?q=*:*&rows=0&wt=json" | jq .response.numFound
  curl -s "http://localhost:8983/solr/biblio/select?q=collection:%22DSpace%22&rows=0" | jq .response.numFound
  ```
- Registros excluídos na origem não somem sozinhos: `harvest/batch-delete.sh <SECAO>` processa os `*.delete`.

### 2.4 Importação MARC (SolrMarc)

```bash
./import-marc.sh /caminho/registros.mrc          # logs em stdout / import/log4j.properties
```

- `marc.permissive = true` e `marc.include_errors = true` (em `import.properties`) gravam falhas de indexação no campo `marc_error`: `curl ".../select?q=marc_error:*&fl=id,marc_error"`.
- Erro de JAR/classe: confira `JAVA_HOME` e a versão do Java.
- Ajuste a verbosidade em `import/log4j.properties`.

---

## 3. Problemas comuns e soluções

### 3.1 Permissão de escrita em `local/cache` e `local/config`

Sintomas: página em branco/500, "Unable to write to cache", assistente de instalação não salva.

```bash
cd /usr/local/vufind
sudo chown -R www-data:www-data local/cache local/config
sudo mkdir -p local/cache/cli && sudo chmod 777 local/cache/cli    # CLI + web
sudo chmod -R g+w local/cache                                       # se usar grupo compartilhado
sudo -u www-data touch local/cache/teste && sudo rm local/cache/teste
```

Cenário misto (Apache `www-data` + cron/CLI com seu usuário): coloque ambos no mesmo grupo e use `chmod g+ws` (setgid) no cache; **ou** rode o CLI com `sudo -u www-data` nos testes. Mensagens de instância adicional (multisite) pedem `chown -R www-data:www-data <instancia>/config/vufind`, criando o diretório antes se não existir (livro §2.5.2). Se SELinux estiver ativo (RHEL/CentOS), verifique contextos (`ausearch -m avc`).

Limpar cache após mudanças de configuração/tema que "não pegam":

```bash
sudo rm -rf local/cache/*   # preserve local/cache/cli se existir: recrie com chmod 777
sudo systemctl reload apache2
```

### 3.2 Conflito de porta do Solr

Sintoma: `./solr.sh start` falha, `Address already in use`, ou VuFind mostra erro de conexão.

```bash
ss -ltnp | grep 8983         # quem usa a porta?
fuser 8983/tcp
./solr.sh stop
```

Para mudar a porta (≥ VuFind 3; o livro cita "linha 70/412", hoje inválidas):

1. `export SOLR_PORT=8081` (ou edite o padrão `SOLR_PORT="8983"` em `solr.sh`; se rodar via systemd, ponha `Environment=SOLR_PORT=8081` no serviço).
2. `local/config/vufind/config.ini` → `[Index] url = http://localhost:8081/solr`.
3. `local/import/import.properties` → `solr.hosturl = http://localhost:8081/solr/biblio/update`.
4. Se usar `[Statistics] solr` ou outras URLs, atualize também.
5. `./solr.sh start` e teste: `curl http://localhost:8081/solr/admin/cores?action=STATUS`.

VuFind 2.x ou anterior: porta em `solr/jetty/etc/jetty.xml` (`jetty.port`).

### 3.3 Sintaxe de `.ini` e `searchspecs.yaml` que quebra a busca

Sintomas: caixa de busca desaparece, página 500 ao abrir a home, "Parse error", facetas sumiram. O livro avisa: facetas com campo inexistente ou erro de sintaxe no `facets.ini` fazem a caixa de busca não ser exibida.

```bash
# INI: valida a sintaxe
php -r 'var_dump(parse_ini_file("local/config/vufind/facets.ini", true));' | head
# YAML: valida
php -r 'require "vendor/autoload.php"; var_dump(\Symfony\Component\Yaml\Yaml::parseFile("local/config/vufind/searchspecs.yaml"));' | head
python3 -c 'import yaml,sys; yaml.safe_load(open("local/config/vufind/searchspecs.yaml"))'
```

Causas típicas:

- `.ini`: valor com caracteres especiais sem aspas (`= Instituição & Cia`) → use `"..."`; seção `[Results]` duplicada; `;` para comentários (não `#`).
- `.yaml`: **indentação com TAB** (somente espaços); alinhamento de `DismaxFields:` / `- campo^peso`; falta de `DismaxHandler: edismax`.
- Campo citado em `facets.ini`/`searchspecs.yaml` não existe no `schema.xml` → erro 400 do Solr (cheque `solr.log`).
- Facetas **na ordem**: a faceta é exibida na ordem do arquivo.
- Cópia parcial: ao copiar um `.ini` para `local/`, ele **substitui** o arquivo padrão inteiro (a menos que use `[Parent_Config]`). Remover seções essenciais quebra a página.
- Para voltar ao estado conhecido: apague o arquivo em `local/config/vufind/` (volta o padrão de `config/vufind/`) e limpe `local/cache`.

> Nota do livro (§4.4): o comando `cp VUFIND_HOME/config/vufind/searchbox.ini searchspecs.yaml ...` está truncado/incorreto; os arquivos a copiar são `searches.ini` e `searchspecs.yaml` de `config/vufind/` para `local/config/vufind/`.

### 3.4 Limpeza e re-indexação total

Necessária após alterar `schema.xml`, mapeamentos que mudam campos, ou quando o índice está corrompido/desatualizado (livro §4.6).

```bash
cd /usr/local/vufind

# 1) Parar o Solr
./solr.sh stop

# 2) Apagar o índice do core (ajuste "biblio" se usar outro core/instância)
rm -rf solr/vufind/biblio/index
rm -rf solr/vufind/biblio/spell*
# (o livro escreve solr/biblio/index; no layout atual o core fica em solr/vufind/biblio)

# 3) Reiniciar
./solr.sh start

# 4) Reimportar TUDO.
#    4a) XML coletado já processado: devolver os arquivos de processed/ para a pasta da fonte
for d in local/harvest/*/; do
  [ -d "$d/processed" ] && mv "$d"/processed/* "$d"/ 2>/dev/null
done
#    4b) Importar cada fonte
cd harvest
sh batch-import-xsl.sh DSPACE dspace.properties
sh batch-import-xsl.sh OJS    ojs.properties
sh batch-import-xsl.sh OMEKA  omeka.properties
#    4c) MARC (se houver)
cd .. && ./import-marc.sh /caminho/registros.mrc

# 5) Reconstruir AlphaBrowse e otimizar
./index-alphabetic-browse.sh
php util/optimize.php
```

Alternativas:

- **Apagar só uma fonte** sem derrubar o índice inteiro: `curl "http://localhost:8983/solr/biblio/update?commit=true" -H 'Content-Type: text/xml' -d '<delete><query>collection:"OJS"</query></delete>'`.
- Se o `schema.xml` mudou o *tipo* de um campo, a re-indexação completa é obrigatória.
- Recoleta completa (se os XML foram perdidos): apague o estado de coleta de cada seção em `local/harvest/<SECAO>/` e rode `php harvest/harvest_oai.php`.

### 3.5 Problemas de URL / Apache

| Sintoma | Causa/Solução |
|---|---|
| 404 em tudo exceto a home | `a2enmod rewrite` e `AllowOverride` conforme `httpd-vufind.conf`; recarregue o Apache |
| CSS/JS quebrados | Alias de `themes` do `httpd-vufind.conf` incorreto; caminho de instalação diferente de `/usr/local/vufind` — reedite o arquivo (ou rode `install.php` de novo); compile CSS em dev (`php public/index.php compile/theme ...`) |
| VuFind na raiz do domínio | Ajuste `[Site] url`, remova o prefixo `/vufind` dos `AliasMatch` e o Alias "general VuFind base"; `DocumentRoot /usr/local/vufind/public` (livro §2.5.1) |
| Link simbólico do `httpd-vufind.conf` quebrado | Reaplique `ln -s .../local/httpd-vufind.conf /etc/apache2/conf-enabled/vufind.conf` |

### 3.6 Banco de dados

- Falha ao criar o banco no assistente: senha de root errada; MySQL só aceita `auth_socket` para root → crie o usuário manualmente (`CREATE DATABASE vufind; CREATE USER ...; GRANT ALL ...`) e informe em `[Database] database = mysql://user:pass@localhost/vufind`.
- Instância adicional não aceita banco existente no assistente: edite `[Database]` manualmente no `config.ini`.
- Migração do esquema após upgrade: `/Upgrade/Home` (ou `/Install/Home`).

### 3.7 Lentidão / memória

- Aumente `memory_limit` (512M) e, no Solr, `SOLR_HEAP`.
- Hierarquias/coleções com muitos registros: use `browseType = Alphabetical` em `[Collections]` (exige AlphaBrowse atualizado).
- Rode `util/optimize.php` periodicamente; reinicie o Solr em manutenção programada.

---

## 4. Verificações rápidas de saúde

```bash
systemctl status apache2 mysql vufind
curl -sI http://localhost/vufind/ | head -1                              # app responde?
curl -s "http://localhost:8983/solr/admin/cores?action=STATUS&wt=json" | jq '.status.biblio.index.numDocs'
tail -n 50 /var/log/apache2/error.log solr/vufind/logs/solr.log
php -l local/config/vufind/config.ini 2>/dev/null; php -r 'var_dump((bool)parse_ini_file("local/config/vufind/config.ini", true));'
```

Se o arquivo de *health check* estiver configurado em `config.ini [System] healthCheckFile`, a existência dele permite que um balanceador tire a instância de rotação.
