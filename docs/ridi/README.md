# Integração RIDI → VuFind

> Primeira integração de fonte externa realizada no ambiente local do projeto de integração de bibliotecas do Ibict.
> Fonte: **RIDI — Repositório Institucional Digital do Ibict** (DSpace 7), via OAI-PMH.
> Data de execução: 11/12/2026 (formato `dim`, coleta de teste); **14/12/2026: migração para o formato `xoai` e coleta completa** ([08-migracao-xoai.md](08-migracao-xoai.md)). Base: VuFind 11.1.0 (este repositório).

Este diretório registra **o que foi feito, por que, e como reproduzir**: a análise da fonte, a configuração da coleta, as decisões de normalização dos metadados, os problemas encontrados e os resultados obtidos. A documentação geral (protocolo OAI-PMH, `oai.ini`, XSLT, casos da ENAP) está em [../integration.md](../integration.md).

## Situação atual

| Item | Situação |
| --- | --- |
| Ambiente local (Docker: PHP 8.2 + Apache, MariaDB 11, Solr 9.8.1) | Funcionando — `http://localhost:8090/vufind` |
| Análise do endpoint OAI-PMH do RIDI | Concluída |
| Formato de coleta | **`xoai`** (até 11/12/2026: `dim`; ver [08](08-migracao-xoai.md)) |
| Coleta completa | Concluída em 14/12/2026: 1.252 registros + 11 exclusões = 1.263 |
| XSLT próprio (`ridi-xoai.xsl`) com normalização | Concluído; mesmas regras do `ridi-dim.xsl`, validado registro a registro contra ele |
| Importação no Solr | 1.252 de 1.252 registros indexados, sem erros |
| Link para o PDF e miniatura | 1.248 registros com link para o arquivo (todos os de acesso aberto) e 1.225 com miniatura |
| Facetas, rótulos e agendamento (cron) | **Pendente**: ver [07-pendencias.md](07-pendencias.md) |

## Fluxo implementado

```
RIDI (DSpace 7)                      VuFind (local)
https://ridi.ibict.br/server/oai/request
        │  OAI-PMH ListRecords, metadataPrefix=xoai
        ▼
harvest/harvest_oai.php RIDI   ── local/harvest/oai.ini [RIDI]
        │  1 arquivo XML por registro, com identifier/datestamp/setSpec/setName injetados
        ▼
local/harvest/RIDI/*.xml  (+ *.delete para registros excluídos)
        │
        ▼
harvest/batch-import-xsl.sh RIDI ridi-xoai.properties
        │  import-xsl.php aplica local/import/xsl/ridi-xoai.xsl
        │  + mapas local/import/translation_maps/ridi_*.properties
        ▼
Solr core "biblio"  ──►  interface VuFind (busca, facetas, página do registro)
        ▲
harvest/batch-delete.sh RIDI   (remove do índice os *.delete)
```

## Documentos

| Arquivo | Conteúdo |
| --- | --- |
| [01-ambiente-local.md](01-ambiente-local.md) | Como o VuFind foi colocado para rodar (Docker), problemas resolvidos, comandos do dia a dia |
| [02-analise-da-fonte.md](02-analise-da-fonte.md) | Análise do endpoint: `Identify`, formatos, sets, perfil dos metadados, escolha do formato |
| [03-coleta.md](03-coleta.md) | Seção `[RIDI]` do `oai.ini` explicada parâmetro a parâmetro; comportamento da coleta; **filtros** (set, data, conteúdo) com contagem por set |
| [04-normalizacao.md](04-normalizacao.md) | **Normalização dos dados**: problemas encontrados nos metadados e regra adotada para cada campo, com exemplo antes/depois |
| [05-importacao-e-resultados.md](05-importacao-e-resultados.md) | Importação, erros encontrados (e correção), números do índice, validação na interface |
| [06-requisicoes-manuais.md](06-requisicoes-manuais.md) | Como consultar o OAI-PMH do RIDI com Postman, curl ou navegador |
| [07-pendencias.md](07-pendencias.md) | Próximos passos, limitações e pontos a decidir com a equipe |
| [08-migracao-xoai.md](08-migracao-xoai.md) | **Migração `dim` → `xoai`**: motivos, estrutura do `xoai`, links de PDF e miniatura, validação de paridade, resultado, como voltar |

## Arquivos da integração

Todos ficam em `local/` (camada de customização do VuFind) — **nenhum arquivo do núcleo foi alterado**.

| Arquivo | Função |
| --- | --- |
| `docker-compose.yml`, `docker/web/` | Ambiente local de desenvolvimento |
| `local/config/vufind/config.ini` | URL, banco, Solr e idioma (`pt-br`) da instância local — *ignorado pelo git* |
| `local/harvest/oai.ini` | Definição da fonte `[RIDI]` |
| `local/import/import.properties` | Aponta o SolrMarc para o Solr do contêiner (`http://solr:8983`) |
| `local/import/ridi-xoai.properties` | Parâmetros da importação do RIDI (XSLT, instituição, base dos links de arquivo etc.) |
| `local/import/xsl/ridi-xoai.xsl` | Transformação XOAI → documento Solr (**em uso**) |
| `local/import/ridi-dim.properties`, `local/import/xsl/ridi-dim.xsl` | Versão para o formato `dim`, usada até 11/12/2026; mantida como alternativa ([08 §8.7](08-migracao-xoai.md#87-voltar-para-o-dim-se-necessário)) |
| `local/import/translation_maps/ridi_language_map.properties` | Normalização de idioma |
| `local/import/translation_maps/ridi_type_map.properties` | Normalização de tipo de documento |
| `local/harvest/RIDI/` | Saída da coleta (`processed/`, `harvest.log`) — dados, não configuração |

## Reprodução rápida

```bash
cd vufind
docker compose up -d --build                         # sobe web, db, solr
docker compose exec -u www-data web php harvest/harvest_oai.php RIDI
docker compose exec -u www-data web harvest/batch-import-xsl.sh RIDI ridi-xoai.properties
docker compose exec -u www-data web harvest/batch-delete.sh RIDI
# abrir http://localhost:8090/vufind
```

A primeira instalação (Composer, banco, `config.ini`) está descrita em [01-ambiente-local.md](01-ambiente-local.md).

A próxima fonte, o catálogo Koha da biblioteca do Ibict, está planejada em [../koha/](../koha/README.md).
