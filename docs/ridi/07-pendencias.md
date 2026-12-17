# 7. Pendências, limitações e próximos passos

> Atualizado em 14/12/2026, após a migração para o formato `xoai` e a coleta completa ([08](08-migracao-xoai.md)).

## 7.1 Próximos passos técnicos

| # | Tarefa | Situação / como |
| --- | --- | --- |
| 1 | ~~Coleta completa (1.263 registros)~~ | **Feito em 14/12/2026**: 1.252 registros indexados + 11 exclusões ([08 §8.6](08-migracao-xoai.md#86-resultado)) |
| 2 | **Faceta "Coleção"** | `collection` já está indexado, mas não aparece nos filtros: criar `local/config/vufind/facets.ini` com `collection = Coleção` em `[Results]` (ou usar herança `[Parent_Config]`) |
| 3 | ~~Rótulo da banca~~ | **Feito**: `local/languages/CreatorRoles/pt-br.ini` com `dgc = "Membro da banca"` e o novo papel `ths-co = "Coorientador"` |
| 4 | Agendamento | Cron diário: `harvest_oai.php RIDI` → `batch-import-xsl.sh RIDI ridi-xoai.properties` → `batch-delete.sh RIDI` (modelo em [../execution.md](../execution.md) §5) |
| 5 | Recoleta completa periódica | Mensal, apagando `last_harvest.txt`, por causa de `deletedRecord = transient` |
| 6 | Versionar a configuração | Os arquivos de `local/harvest/oai.ini`, `local/import/*`, `local/languages/*` e `docker/` não estão no git. Decidir se entram no fork institucional (`projetos-codic-ibict/vufind`) |
| 7 | **Rótulo dos links** | A página do registro mostra os links (handle e PDF) com a URL crua como texto, porque o `SolrDefault` não tem rótulo para `url`. Para exibir "Página no RIDI" e "Texto completo (PDF)", é preciso um *record driver* próprio (`getURLs()`) ou um template do tema |
| 8 | Busca em texto completo | O `xoai` traz o bundle `TEXT` (texto extraído do PDF pelo DSpace, em 1.237 registros). Ele pode alimentar o campo `fulltext` do Solr (via `VuFind::harvestWithParser` ou uma etapa própria), o que permite buscar dentro dos documentos. É preciso avaliar o tamanho do índice e o tempo de importação |

## 7.2 Limitações conhecidas da normalização

| Limitação | Exemplo | Opções |
| --- | --- | --- |
| **Assuntos com variação de caixa** não são unificados | Na amostra de 98, a faceta tinha "Ciência da Informação" (21), "Ciência da informação" (3) e "ciência da Informação" (1): 473 termos, 14 grupos com variação de maiúsculas/pontuação. **Na coleção completa: 4.221 termos, 297 grupos** que só diferem por caixa, acento ou ponto final | (a) padronizar no RIDI (correção na origem; preferível); (b) normalizar no XSLT (ex.: primeira letra maiúscula, resto como está) via função PHP em classe própria; (c) aceitar |
| Assuntos em pt e en no mesmo campo | "Ciência da Informação" e "Information Science" como termos distintos | Exige identificar o idioma do termo; o RIDI marca todos como `pt_BR`, então o atributo não ajuda |
| `dc.rights` inconsistente | "Acesso Aberto" / "Acesso aberto", **32 registros com mensagem de erro do DSpace** ("An error occurred getting the license - uri.") | Não mapeado atualmente. As mensagens de erro devem ser corrigidas no RIDI. O status de acesso confiável é `others/access-status` do `xoai` |
| Campos sem destino no esquema | Lattes, ORCID, área CNPq, programa de pós-graduação, DOI, citação | Campos dinâmicos (`*_str_mv`) + `facets.ini` + templates do tema |
| Datas | Só o ano de `dc.date.issued` é indexado; 1 registro sem data (`ridi-123456789-21`) | Suficiente para facetas; data completa continua em `allfields` |
| Tipo "Outro" | 1 registro com `dc.type = Outro` | Verificar no RIDI |
| ~~Links para PDF~~ | **Resolvido com o `xoai`**: link direto para os arquivos públicos ([08 §8.4](08-migracao-xoai.md#84-links-de-arquivo-e-miniatura)) | — |

## 7.3 Pontos a esclarecer com a equipe

- ~~**Host `ridi.prod.ibict.br`**~~: **resolvido**. Ele redireciona (HTTP 301) para `ridi.ibict.br`, que é o host canônico. Os links de arquivo do `xoai` são reescritos para `ridi.ibict.br`. Vale avisar a equipe do RIDI que o `xoai` (e o identificador interno em `others/identifier`) ainda publica o host antigo, o que indica `dspace.server.url`/`dspace.ui.url` desatualizados na configuração do DSpace. O e-mail do repositório também é o padrão de instalação (`dspace-help@myu.edu`).
- **Qualidade de metadados na origem**: variações de caixa em assuntos e direitos, mensagens de erro em `dc.rights`, `dc.language` com texto livre ("Português", "Inglês") ao lado de códigos, e uso misto de ISO 639-2/T e /B (`fra`). Corrigir no RIDI beneficia todos os consumidores do OAI, não só o VuFind.
- **Interface**: quais facetas a equipe quer (coleção? programa? área CNPq?) e como o RIDI deve ser identificado ao lado de outras fontes (hoje: `institution = Ibict`, `building = RIDI`).
- **Deploy**: o ambiente Docker é de desenvolvimento (senhas fixas, modo `development`). A configuração de produção deve ser alinhada com a equipe de implantação.

## 7.4 Relação com a integração do Koha

O RIDI foi a primeira fonte efetivamente coletada e indexada. O que foi validado aqui e se reaproveita no Koha:

- ambiente local completo (VuFind, Solr, banco) e o caminho **SolrMarc** (`import-marc.sh`), testado com registros MARC de exemplo;
- o padrão de configuração por fonte em `local/` (seção no `oai.ini`, prefixo de ID próprio, `.properties`, mapas de tradução);
- o procedimento de validação: `--test-only`, envio manual ao Solr, logs e **perfil dos metadados sobre a coleção completa**, não só sobre uma amostra. Este último ponto foi aprendido aqui: os defeitos do ORCID, do coorientador e do `fra` só apareceram com os 1.252 registros.

O endpoint OAI-PMH do Koha (`https://catalogo.biblioteca.ibict.br/cgi-bin/koha/oai.pl`) já foi analisado. O plano está em [../koha/](../koha/README.md).
