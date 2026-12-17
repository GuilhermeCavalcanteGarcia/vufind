<!-- RIDI (Repositório Institucional Digital do Ibict, DSpace 7) - DIM -> Solr biblio

     ALTERNATIVA: a coleta em uso é a do formato xoai (ridi-xoai.xsl, desde 14/12/2026).

     Baseado em import/xsl/dspace-dim.xsl (VuFind 11.1), adaptado aos metadados do RIDI:
       - autoria em dc.creator (o original só lê dc.contributor.author -> registros sem autor);
       - orientadores (dc.contributor.advisorN), coorientadores (advisor-coN) e banca (refereeN)
         em author2, com papéis "ths" (Orientador), "ths-co" (Coorientador, código local) e "dgc";
       - idioma em dc.language com códigos ISO 639-2 ("por") ou texto livre ("Português");
       - resumo em dc.description.abstract e dc.description.resumo;
       - dc.type normalizado por ridi_type_map.properties;
       - coleções DSpace (sets col_*) em "collection", a partir do setName injetado pelo harvester;
       - handle convertido para https.

     Requer, em oai.ini: injectId = "identifier", injectDate = "datestamp",
     injectSetSpec = "setSpec", injectSetName = "setName".
-->
<xsl:stylesheet version="1.0"
                xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
                xmlns:dim="http://www.dspace.org/xmlns/dspace/dim"
                xmlns:php="http://php.net/xsl"
                exclude-result-prefixes="dim php">
    <xsl:output method="xml" indent="yes" encoding="utf-8"/>
    <xsl:param name="institution">Ibict</xsl:param>
    <xsl:param name="building">RIDI</xsl:param>
    <xsl:param name="id_tag_name">identifier</xsl:param>
    <xsl:param name="change_tracking_core">biblio</xsl:param>
    <xsl:param name="change_tracking_date_tag_name"></xsl:param>
    <xsl:param name="workKey_include_regEx"></xsl:param>
    <xsl:param name="workKey_exclude_regEx"></xsl:param>
    <xsl:param name="workKey_transliterator_rules">:: NFD; :: lower; :: Latin; :: [^[:letter:] [:number:]] Remove; :: NFKC;</xsl:param>

    <xsl:template match="/">
        <xsl:apply-templates select="dim:dim"/>
    </xsl:template>

    <xsl:template match="dim:dim">
        <xsl:variable name="authors" select="dim:field[@element='creator' and not(@qualifier)]
                                             | dim:field[@element='contributor' and @qualifier='author']"/>
        <xsl:variable name="title" select="normalize-space(dim:field[@element='title' and not(@qualifier)][1])"/>
        <xsl:variable name="year" select="substring(normalize-space(dim:field[@element='date' and @qualifier='issued'][1]), 1, 4)"/>
        <add>
            <doc>
                <!-- ID (injetado pelo harvester: ridi-123456789-147) -->
                <field name="id"><xsl:value-of select="normalize-space(*[name()=$id_tag_name])"/></field>
                <field name="record_format">dspace</field>

                <xsl:for-each select="dim:field[string-length(normalize-space(.)) > 0]">
                    <field name="allfields"><xsl:value-of select="normalize-space(.)"/></field>
                </xsl:for-each>

                <field name="institution"><xsl:value-of select="$institution"/></field>
                <field name="building"><xsl:value-of select="$building"/></field>

                <!-- Coleções DSpace: setName que segue um setSpec col_* -->
                <xsl:for-each select="setName[preceding-sibling::setSpec[1][starts-with(., 'col_')]]">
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
                <xsl:for-each select="dim:field[@element='title' and @qualifier='alternative']">
                    <field name="title_alt"><xsl:value-of select="normalize-space(.)"/></field>
                </xsl:for-each>

                <!-- AUTORIA -->
                <xsl:for-each select="$authors">
                    <field name="author"><xsl:value-of select="normalize-space(.)"/></field>
                </xsl:for-each>
                <xsl:if test="$authors">
                    <field name="author_sort"><xsl:value-of select="normalize-space($authors[1])"/></field>
                </xsl:if>

                <!-- ORIENTADORES (ths), COORIENTADORES (ths-co, código local) E BANCA (dgc):
                     qualificador sem os dígitos = advisor | advisor-co | referee
                     (exclui advisor1Lattes, advisor1ID/ORCID etc.) -->
                <xsl:for-each select="dim:field[@element='contributor' and translate(@qualifier, '0123456789', '') = 'advisor']">
                    <field name="author2"><xsl:value-of select="normalize-space(.)"/></field>
                    <field name="author2_role">ths</field>
                </xsl:for-each>
                <xsl:for-each select="dim:field[@element='contributor' and translate(@qualifier, '0123456789', '') = 'advisor-co']">
                    <field name="author2"><xsl:value-of select="normalize-space(.)"/></field>
                    <field name="author2_role">ths-co</field>
                </xsl:for-each>
                <xsl:for-each select="dim:field[@element='contributor' and translate(@qualifier, '0123456789', '') = 'referee']">
                    <field name="author2"><xsl:value-of select="normalize-space(.)"/></field>
                    <field name="author2_role">dgc</field>
                </xsl:for-each>
                <!-- Demais contribuidores (dc.contributor sem qualificador, other) -->
                <xsl:for-each select="dim:field[@element='contributor' and (not(@qualifier) or @qualifier='other')]">
                    <field name="author2"><xsl:value-of select="normalize-space(.)"/></field>
                    <field name="author2_role">-</field>
                </xsl:for-each>
                <xsl:for-each select="dim:field[@element='contributor' and @qualifier='editor']">
                    <field name="author_corporate"><xsl:value-of select="normalize-space(.)"/></field>
                </xsl:for-each>

                <!-- ASSUNTOS (palavras-chave; a área CNPq fica só em allfields) -->
                <xsl:for-each select="(dim:field[@element='subject' and (not(@qualifier) or @qualifier='alternative')]
                                       | dim:field[@mdschema='dcterms' and @element='subject'])
                                      [not(normalize-space(.) = preceding-sibling::dim:field[@element='subject'])]">
                    <field name="topic"><xsl:value-of select="normalize-space(.)"/></field>
                    <field name="topic_facet"><xsl:value-of select="normalize-space(.)"/></field>
                </xsl:for-each>

                <!-- DATA (apenas o ano, para facet de intervalo e ordenação) -->
                <xsl:if test="string-length($year) = 4">
                    <field name="publishDate"><xsl:value-of select="$year"/></field>
                    <field name="publishDateRange"><xsl:value-of select="$year"/></field>
                    <field name="publishDateSort"><xsl:value-of select="$year"/></field>
                </xsl:if>

                <!-- IDIOMA: texto livre -> ISO 639-2 -> nome (Portuguese) -->
                <xsl:for-each select="dim:field[@element='language']">
                    <field name="language">
                        <xsl:value-of select="php:function('VuFind::mapString',
                            php:function('VuFind::mapString', normalize-space(.), 'ridi_language_map.properties'),
                            'language_map.properties')"/>
                    </field>
                </xsl:for-each>

                <!-- EDITORA (só dc.publisher sem qualificador; .country/.program etc. ficam em allfields) -->
                <xsl:for-each select="dim:field[@element='publisher' and not(@qualifier)]">
                    <field name="publisher"><xsl:value-of select="normalize-space(.)"/></field>
                </xsl:for-each>

                <!-- TIPO -> format -->
                <xsl:for-each select="dim:field[@element='type' and not(@qualifier)]">
                    <field name="format">
                        <xsl:value-of select="php:function('VuFind::mapString', normalize-space(.), 'ridi_type_map.properties')"/>
                    </field>
                </xsl:for-each>

                <!-- RESUMOS: "description" é monovalorado no schema -> concatena,
                     dc.description.resumo (pt) antes de dc.description.abstract -->
                <xsl:variable name="abstracts" select="dim:field[@element='description' and @qualifier='resumo']
                                                       | dim:field[@element='description' and @qualifier='abstract']"/>
                <xsl:if test="$abstracts">
                    <field name="description">
                        <xsl:for-each select="dim:field[@element='description' and @qualifier='resumo']">
                            <xsl:value-of select="normalize-space(.)"/><xsl:text>&#xA;&#xA;</xsl:text>
                        </xsl:for-each>
                        <xsl:for-each select="dim:field[@element='description' and @qualifier='abstract']">
                            <xsl:value-of select="normalize-space(.)"/>
                            <xsl:if test="position() != last()"><xsl:text>&#xA;&#xA;</xsl:text></xsl:if>
                        </xsl:for-each>
                    </field>
                </xsl:if>

                <!-- PERIÓDICO / CONTÊINER -->
                <xsl:if test="dim:field[@element='relation' and @qualifier='ispartof']">
                    <field name="container_title">
                        <xsl:value-of select="normalize-space(dim:field[@element='relation' and @qualifier='ispartof'][1])"/>
                    </field>
                </xsl:if>
                <xsl:if test="dim:field[@element='citation' and @qualifier='volume']">
                    <field name="container_volume"><xsl:value-of select="normalize-space(dim:field[@element='citation' and @qualifier='volume'][1])"/></field>
                </xsl:if>
                <xsl:if test="dim:field[@element='citation' and @qualifier='issue']">
                    <field name="container_issue"><xsl:value-of select="normalize-space(dim:field[@element='citation' and @qualifier='issue'][1])"/></field>
                </xsl:if>
                <xsl:if test="dim:field[@element='citation' and @qualifier='spage']">
                    <field name="container_start_page"><xsl:value-of select="normalize-space(dim:field[@element='citation' and @qualifier='spage'][1])"/></field>
                </xsl:if>

                <!-- IDENTIFICADORES -->
                <xsl:for-each select="dim:field[@element='identifier' and @qualifier='isbn']">
                    <field name="isbn"><xsl:value-of select="normalize-space(.)"/></field>
                </xsl:for-each>
                <xsl:for-each select="dim:field[@element='identifier' and @qualifier='issn']">
                    <field name="issn"><xsl:value-of select="normalize-space(.)"/></field>
                </xsl:for-each>
                <xsl:for-each select="dim:field[@element='identifier' and @qualifier='uri']">
                    <field name="url">
                        <xsl:choose>
                            <xsl:when test="starts-with(normalize-space(.), 'http://ridi.ibict.br/')">
                                <xsl:value-of select="concat('https://', substring-after(normalize-space(.), 'http://'))"/>
                            </xsl:when>
                            <xsl:otherwise><xsl:value-of select="normalize-space(.)"/></xsl:otherwise>
                        </xsl:choose>
                    </field>
                </xsl:for-each>

                <!-- WORK KEYS (agrupamento de versões) -->
                <xsl:for-each select="php:function('VuFindWorkKeys::getWorkKeys', '', $title,
                                      php:function('VuFind::stripArticles', $title), $authors,
                                      $workKey_include_regEx, $workKey_exclude_regEx, $workKey_transliterator_rules)/workKey">
                    <field name="work_keys_str_mv"><xsl:value-of select="."/></field>
                </xsl:for-each>

                <!-- CHANGE TRACKING (first_indexed / last_indexed, usados em "Novos itens") -->
                <xsl:if test="$change_tracking_date_tag_name">
                    <field name="first_indexed">
                        <xsl:value-of select="php:function('VuFind::getFirstIndexed', $change_tracking_core, normalize-space(string(*[name()=$id_tag_name])), normalize-space(*[name()=$change_tracking_date_tag_name]))"/>
                    </field>
                    <field name="last_indexed">
                        <xsl:value-of select="php:function('VuFind::getLastIndexed', $change_tracking_core, normalize-space(string(*[name()=$id_tag_name])), normalize-space(*[name()=$change_tracking_date_tag_name]))"/>
                    </field>
                </xsl:if>
            </doc>
        </add>
    </xsl:template>
</xsl:stylesheet>
