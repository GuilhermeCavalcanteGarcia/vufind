<!-- RIDI (Repositório Institucional Digital do Ibict, DSpace 7) - XOAI -> Solr biblio

     Substitui ridi-dim.xsl (formato dim) a partir de 14/12/2026. Mesmas regras de normalização
     (ver docs/ridi/04-normalizacao.md), lidas da estrutura aninhada do xoai:

       <element name="dc">                         esquema
         <element name="contributor">              elemento
           <element name="advisor1">               qualificador (opcional)
             <element name="none">                 idioma do valor (none, pt_BR, en...)
               <field name="value">Souza, ...</field>

     Um valor SEM qualificador tem o nível de idioma logo abaixo do elemento
     (dc/language/pt_BR/value); COM qualificador, há um nível a mais (dc/creator/Lattes/pt_BR/value).
     Por isso "sem qualificador" = elemento/*/field e "qualificador Q" = elemento/Q/*/field.

     Orientadores (ths), coorientadores (ths-co) e banca (dgc) são reconhecidos pelo qualificador
     sem dígitos; campos derivados (…Lattes, …ID) ficam só em allfields.

     Acréscimos em relação ao dim (dados que só o xoai traz, bloco "bundles"):
       - url: além do handle, link direto para cada arquivo do bundle ORIGINAL com leitura anônima;
       - thumbnail: miniatura gerada pelo DSpace (bundle THUMBNAIL), exibida como capa.
     Os bitstreams vêm com host ridi.prod.ibict.br (que redireciona para ridi.ibict.br); o link é
     reconstruído a partir do UUID com $bitstream_base_url, que entrega o arquivo em si
     (/bitstreams/UUID/download é uma página HTML do DSpace).

     Requer, em oai.ini: metadataPrefix = xoai, injectId = "identifier", injectDate = "datestamp",
     injectSetSpec = "setSpec", injectSetName = "setName". Os elementos injetados herdam o namespace
     padrão do xoai, por isso são lidos por local-name().
-->
<xsl:stylesheet version="1.0"
                xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
                xmlns:x="http://www.lyncode.com/xoai"
                xmlns:php="http://php.net/xsl"
                exclude-result-prefixes="x php">
    <xsl:output method="xml" indent="yes" encoding="utf-8"/>
    <xsl:param name="institution">Ibict</xsl:param>
    <xsl:param name="building">RIDI</xsl:param>
    <xsl:param name="id_tag_name">identifier</xsl:param>
    <xsl:param name="change_tracking_core">biblio</xsl:param>
    <xsl:param name="change_tracking_date_tag_name"></xsl:param>
    <xsl:param name="bitstream_base_url">https://ridi.ibict.br/server/api/core/bitstreams/</xsl:param>
    <xsl:param name="workKey_include_regEx"></xsl:param>
    <xsl:param name="workKey_exclude_regEx"></xsl:param>
    <xsl:param name="workKey_transliterator_rules">:: NFD; :: lower; :: Latin; :: [^[:letter:] [:number:]] Remove; :: NFKC;</xsl:param>

    <!-- Assuntos (dc.subject, dc.subject.alternative, dcterms.subject), para remover repetições.
         dc.subject.cnpq não casa: abaixo de "cnpq" há outro nível antes do field. -->
    <xsl:key name="subject"
             match="x:metadata/x:element[@name='dc' or @name='dcterms']/x:element[@name='subject']/x:element/x:field[@name='value']
                  | x:metadata/x:element[@name='dc']/x:element[@name='subject']/x:element[@name='alternative']/x:element/x:field[@name='value']"
             use="normalize-space(.)"/>

    <xsl:template match="/">
        <xsl:apply-templates select="x:metadata"/>
    </xsl:template>

    <xsl:template match="x:metadata">
        <xsl:variable name="dc" select="x:element[@name='dc']"/>
        <xsl:variable name="id" select="normalize-space(*[local-name()=$id_tag_name])"/>
        <xsl:variable name="authors" select="$dc/x:element[@name='creator']/x:element/x:field[@name='value']
                                             | $dc/x:element[@name='contributor']/x:element[@name='author']/x:element/x:field[@name='value']"/>
        <xsl:variable name="title" select="normalize-space($dc/x:element[@name='title']/x:element/x:field[@name='value'][1])"/>
        <xsl:variable name="year" select="substring(normalize-space($dc/x:element[@name='date']/x:element[@name='issued']/x:element/x:field[@name='value'][1]), 1, 4)"/>
        <xsl:variable name="contributor" select="$dc/x:element[@name='contributor']"/>
        <xsl:variable name="description" select="$dc/x:element[@name='description']"/>
        <xsl:variable name="identifier" select="$dc/x:element[@name='identifier']"/>
        <!-- Arquivos com leitura anônima (READ para o grupo Anonymous) -->
        <xsl:variable name="public_bitstreams"
                      select="x:element[@name='bundles']/x:element[@name='bundle']/x:element[@name='bitstreams']/x:element[@name='bitstream']
                              [x:element[@name='resourcePolicies']/x:element[@name='resourcePolicy']
                                 [x:field[@name='group']='Anonymous' and x:field[@name='action']='READ']]"/>
        <add>
            <doc>
                <!-- ID (injetado pelo harvester: ridi-123456789-147) -->
                <field name="id"><xsl:value-of select="$id"/></field>
                <field name="record_format">dspace</field>

                <!-- Todos os metadados descritivos (fora bundles/others/repository/license) -->
                <xsl:for-each select="x:element[not(@name='bundles' or @name='others' or @name='repository' or @name='license')]
                                      //x:field[@name='value'][string-length(normalize-space(.)) > 0]">
                    <field name="allfields"><xsl:value-of select="normalize-space(.)"/></field>
                </xsl:for-each>

                <field name="institution"><xsl:value-of select="$institution"/></field>
                <field name="building"><xsl:value-of select="$building"/></field>

                <!-- Coleções DSpace: setName que segue um setSpec col_* -->
                <xsl:for-each select="*[local-name()='setName'][preceding-sibling::*[local-name()='setSpec'][1][starts-with(., 'col_')]]">
                    <field name="collection"><xsl:value-of select="normalize-space(.)"/></field>
                </xsl:for-each>

                <!-- TÍTULO -->
                <xsl:if test="$title">
                    <field name="title"><xsl:value-of select="$title"/></field>
                    <field name="title_short"><xsl:value-of select="$title"/></field>
                    <field name="title_full"><xsl:value-of select="$title"/></field>
                    <field name="title_sort">
                        <xsl:value-of select="php:function('VuFind::titleSortLower', php:function('VuFind::stripArticles', $title))"/>
                    </field>
                </xsl:if>
                <xsl:for-each select="$dc/x:element[@name='title']/x:element[@name='alternative']/x:element/x:field[@name='value']">
                    <field name="title_alt"><xsl:value-of select="normalize-space(.)"/></field>
                </xsl:for-each>

                <!-- AUTORIA (dc.creator sem qualificador; dc.creator.Lattes fica de fora) -->
                <xsl:for-each select="$authors">
                    <field name="author"><xsl:value-of select="normalize-space(.)"/></field>
                </xsl:for-each>
                <xsl:if test="$authors">
                    <field name="author_sort"><xsl:value-of select="normalize-space($authors[1])"/></field>
                </xsl:if>

                <!-- ORIENTADORES, COORIENTADORES E BANCA.
                     Qualificador sem os dígitos = advisor | advisor-co | referee. Assim ficam de fora
                     advisor1Lattes, advisor1ID (ORCID), referee2Lattes etc., que são URLs, não nomes. -->
                <xsl:for-each select="$contributor/x:element[translate(@name, '0123456789', '') = 'advisor']/x:element/x:field[@name='value']">
                    <field name="author2"><xsl:value-of select="normalize-space(.)"/></field>
                    <field name="author2_role">ths</field>
                </xsl:for-each>
                <!-- "ths-co" é um código local (não há coorientador na lista MARC de relatores);
                     rótulo em local/languages/CreatorRoles/*.ini -->
                <xsl:for-each select="$contributor/x:element[translate(@name, '0123456789', '') = 'advisor-co']/x:element/x:field[@name='value']">
                    <field name="author2"><xsl:value-of select="normalize-space(.)"/></field>
                    <field name="author2_role">ths-co</field>
                </xsl:for-each>
                <xsl:for-each select="$contributor/x:element[translate(@name, '0123456789', '') = 'referee']/x:element/x:field[@name='value']">
                    <field name="author2"><xsl:value-of select="normalize-space(.)"/></field>
                    <field name="author2_role">dgc</field>
                </xsl:for-each>
                <!-- Demais contribuidores (dc.contributor sem qualificador, other) -->
                <xsl:for-each select="$contributor/x:element/x:field[@name='value']
                                      | $contributor/x:element[@name='other']/x:element/x:field[@name='value']">
                    <field name="author2"><xsl:value-of select="normalize-space(.)"/></field>
                    <field name="author2_role">-</field>
                </xsl:for-each>
                <xsl:for-each select="$contributor/x:element[@name='editor']/x:element/x:field[@name='value']">
                    <field name="author_corporate"><xsl:value-of select="normalize-space(.)"/></field>
                </xsl:for-each>

                <!-- ASSUNTOS (sem repetição; a área CNPq fica só em allfields) -->
                <xsl:for-each select="(x:element[@name='dc' or @name='dcterms']/x:element[@name='subject']/x:element/x:field[@name='value']
                                       | $dc/x:element[@name='subject']/x:element[@name='alternative']/x:element/x:field[@name='value'])
                                      [generate-id() = generate-id(key('subject', normalize-space(.))[1])]">
                    <field name="topic"><xsl:value-of select="normalize-space(.)"/></field>
                    <field name="topic_facet"><xsl:value-of select="normalize-space(.)"/></field>
                </xsl:for-each>

                <!-- DATA (apenas o ano, para facet de intervalo e ordenação) -->
                <xsl:if test="string-length($year) = 4">
                    <field name="publishDate"><xsl:value-of select="$year"/></field>
                    <field name="publishDateRange"><xsl:value-of select="$year"/></field>
                    <field name="publishDateSort"><xsl:value-of select="$year"/></field>
                </xsl:if>

                <!-- IDIOMA (dc.language com e sem qualificador): texto livre -> ISO 639-2 -> nome -->
                <xsl:for-each select="$dc/x:element[@name='language']//x:field[@name='value']">
                    <field name="language">
                        <xsl:value-of select="php:function('VuFind::mapString',
                            php:function('VuFind::mapString', normalize-space(.), 'ridi_language_map.properties'),
                            'language_map.properties')"/>
                    </field>
                </xsl:for-each>

                <!-- EDITORA (só dc.publisher sem qualificador; .country/.program etc. ficam em allfields) -->
                <xsl:for-each select="$dc/x:element[@name='publisher']/x:element/x:field[@name='value']">
                    <field name="publisher"><xsl:value-of select="normalize-space(.)"/></field>
                </xsl:for-each>

                <!-- TIPO -> format -->
                <xsl:for-each select="$dc/x:element[@name='type']/x:element/x:field[@name='value']">
                    <field name="format">
                        <xsl:value-of select="php:function('VuFind::mapString', normalize-space(.), 'ridi_type_map.properties')"/>
                    </field>
                </xsl:for-each>

                <!-- RESUMOS: "description" é monovalorado no schema -> concatena,
                     dc.description.resumo (pt) antes de dc.description.abstract -->
                <xsl:variable name="resumo" select="$description/x:element[@name='resumo']/x:element/x:field[@name='value']"/>
                <xsl:variable name="abstract" select="$description/x:element[@name='abstract']/x:element/x:field[@name='value']"/>
                <xsl:if test="$resumo or $abstract">
                    <field name="description">
                        <xsl:for-each select="$resumo">
                            <xsl:value-of select="normalize-space(.)"/><xsl:text>&#xA;&#xA;</xsl:text>
                        </xsl:for-each>
                        <xsl:for-each select="$abstract">
                            <xsl:value-of select="normalize-space(.)"/>
                            <xsl:if test="position() != last()"><xsl:text>&#xA;&#xA;</xsl:text></xsl:if>
                        </xsl:for-each>
                    </field>
                </xsl:if>

                <!-- PERIÓDICO / CONTÊINER -->
                <xsl:variable name="ispartof" select="$dc/x:element[@name='relation']/x:element[@name='ispartof']/x:element/x:field[@name='value']"/>
                <xsl:if test="$ispartof">
                    <field name="container_title"><xsl:value-of select="normalize-space($ispartof[1])"/></field>
                </xsl:if>
                <xsl:call-template name="first-value">
                    <xsl:with-param name="solr" select="'container_volume'"/>
                    <xsl:with-param name="values" select="$dc/x:element[@name='citation']/x:element[@name='volume']/x:element/x:field[@name='value']"/>
                </xsl:call-template>
                <xsl:call-template name="first-value">
                    <xsl:with-param name="solr" select="'container_issue'"/>
                    <xsl:with-param name="values" select="$dc/x:element[@name='citation']/x:element[@name='issue']/x:element/x:field[@name='value']"/>
                </xsl:call-template>
                <xsl:call-template name="first-value">
                    <xsl:with-param name="solr" select="'container_start_page'"/>
                    <xsl:with-param name="values" select="$dc/x:element[@name='citation']/x:element[@name='spage']/x:element/x:field[@name='value']"/>
                </xsl:call-template>

                <!-- IDENTIFICADORES -->
                <xsl:for-each select="$identifier/x:element[@name='isbn']/x:element/x:field[@name='value']">
                    <field name="isbn"><xsl:value-of select="normalize-space(.)"/></field>
                </xsl:for-each>
                <xsl:for-each select="$identifier/x:element[@name='issn']/x:element/x:field[@name='value']">
                    <field name="issn"><xsl:value-of select="normalize-space(.)"/></field>
                </xsl:for-each>

                <!-- LINKS: 1º o handle (página do item), depois os arquivos públicos do bundle ORIGINAL -->
                <xsl:for-each select="$identifier/x:element[@name='uri']/x:element/x:field[@name='value']">
                    <field name="url">
                        <xsl:choose>
                            <xsl:when test="starts-with(normalize-space(.), 'http://ridi.ibict.br/')">
                                <xsl:value-of select="concat('https://', substring-after(normalize-space(.), 'http://'))"/>
                            </xsl:when>
                            <xsl:otherwise><xsl:value-of select="normalize-space(.)"/></xsl:otherwise>
                        </xsl:choose>
                    </field>
                </xsl:for-each>
                <xsl:for-each select="$public_bitstreams[../../x:field[@name='name']='ORIGINAL']">
                    <xsl:variable name="uuid" select="substring-before(substring-after(x:field[@name='url'], '/bitstreams/'), '/')"/>
                    <xsl:if test="$uuid">
                        <field name="url"><xsl:value-of select="concat($bitstream_base_url, $uuid, '/content')"/></field>
                    </xsl:if>
                </xsl:for-each>

                <!-- MINIATURA (1ª imagem pública do bundle THUMBNAIL) -->
                <xsl:variable name="thumb_uuid"
                              select="substring-before(substring-after($public_bitstreams[../../x:field[@name='name']='THUMBNAIL'][1]/x:field[@name='url'], '/bitstreams/'), '/')"/>
                <xsl:if test="$thumb_uuid">
                    <field name="thumbnail"><xsl:value-of select="concat($bitstream_base_url, $thumb_uuid, '/content')"/></field>
                </xsl:if>

                <!-- WORK KEYS (agrupamento de versões) -->
                <xsl:for-each select="php:function('VuFindWorkKeys::getWorkKeys', '', $title,
                                      php:function('VuFind::stripArticles', $title), $authors,
                                      $workKey_include_regEx, $workKey_exclude_regEx, $workKey_transliterator_rules)/workKey">
                    <field name="work_keys_str_mv"><xsl:value-of select="."/></field>
                </xsl:for-each>

                <!-- CHANGE TRACKING: first_indexed = 1ª indexação no VuFind; last_indexed muda
                     quando o datestamp do registro muda -->
                <xsl:if test="$change_tracking_date_tag_name">
                    <field name="first_indexed">
                        <xsl:value-of select="php:function('VuFind::getFirstIndexed', $change_tracking_core, $id, normalize-space(*[local-name()=$change_tracking_date_tag_name]))"/>
                    </field>
                    <field name="last_indexed">
                        <xsl:value-of select="php:function('VuFind::getLastIndexed', $change_tracking_core, $id, normalize-space(*[local-name()=$change_tracking_date_tag_name]))"/>
                    </field>
                </xsl:if>
            </doc>
        </add>
    </xsl:template>

    <!-- Gera <field name="$solr"> com o 1º valor não vazio de $values (campos monovalorados) -->
    <xsl:template name="first-value">
        <xsl:param name="solr"/>
        <xsl:param name="values"/>
        <xsl:if test="$values">
            <field name="{$solr}"><xsl:value-of select="normalize-space($values[1])"/></field>
        </xsl:if>
    </xsl:template>
</xsl:stylesheet>
