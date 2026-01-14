-- ============================================================================
-- SCRIPTS DE TESTE - P_RESSEGURO_SEMANAL
-- PROBLEMA: Campo PREMIO não traz dados
-- ============================================================================

-- ############################################################################
-- TESTE 1: VERIFICAR CERTIFICADOS COM PREMIO NULL/ZERADO
-- ############################################################################
-- Objetivo: Identificar certificados vigentes que deveriam ter prêmio mas estão NULL ou ZERO
-- Execute este teste primeiro para entender a dimensão do problema

SELECT 
    ce.cace_casu_cd_sucursal AS sucursal,
    ce.cace_carp_cd_ramo AS ramo,
    ce.cace_capo_nu_poliza AS apolice,
    ce.cace_nu_certificado AS certificado,
    ce.cace_nu_endoso AS endoso,
    ce.cace_mt_prima_pura AS premio_certificado,
    ce.cace_st_certificado AS status,
    TO_CHAR(ce.cace_fe_desde, 'DD/MM/YYYY') AS data_inicio,
    TO_CHAR(ce.cace_fe_hasta, 'DD/MM/YYYY') AS data_fim,
    CASE 
        WHEN ce.cace_mt_prima_pura IS NULL THEN 'PREMIO NULL'
        WHEN ce.cace_mt_prima_pura = 0 THEN 'PREMIO ZERADO'
    END AS diagnostico
FROM CART_CERTIFICADOS ce
WHERE ce.cace_st_certificado = 1
  AND ce.cace_fe_hasta > TRUNC(TO_DATE('14102026', 'ddmmyyyy'))
  AND ce.cace_casu_cd_sucursal = '1'
  AND ce.cace_carp_cd_ramo = '98'
  AND ce.cace_nu_certificado > 0
  AND (ce.cace_mt_prima_pura IS NULL OR ce.cace_mt_prima_pura = 0)
  AND NOT EXISTS (
      SELECT 1
      FROM BATB_XML bx
      WHERE bx.bxml_casu_cd_sucursal = ce.CACE_CASU_CD_SUCURSAL
        AND bx.bxml_carp_cd_ramo = ce.CACE_CARP_CD_RAMO
        AND bx.bxml_capo_nu_poliza = ce.CACE_CAPO_NU_POLIZA
        AND bx.bxml_tag = '<TIPO_APOLICE>'
        AND UPPER(bx.bxml_valor) = 'FINANCEIRA'
  )
ORDER BY ce.cace_capo_nu_poliza, ce.cace_nu_certificado;

-- Estatística
SELECT 
    COUNT(*) AS total_certificados_sem_premio,
    COUNT(CASE WHEN ce.cace_mt_prima_pura IS NULL THEN 1 END) AS qtd_null,
    COUNT(CASE WHEN ce.cace_mt_prima_pura = 0 THEN 1 END) AS qtd_zerado
FROM CART_CERTIFICADOS ce
WHERE ce.cace_st_certificado = 1
  AND ce.cace_fe_hasta > TRUNC(TO_DATE('14102026', 'ddmmyyyy'))
  AND ce.cace_casu_cd_sucursal = '1'
  AND ce.cace_carp_cd_ramo = '98'
  AND (ce.cace_mt_prima_pura IS NULL OR ce.cace_mt_prima_pura = 0);


-- ############################################################################
-- TESTE 2: VERIFICAR CANCELAMENTOS DA SEMANA (USEG-1863)
-- ############################################################################
-- Objetivo: Verificar os cancelamentos E1 que estão sendo capturados
-- Este é o cenário mais crítico onde o problema ocorre

SELECT 
    cce.cacw_casu_cd_sucursal AS sucursal,
    cce.cacw_carp_cd_ramo AS ramo,
    cce.cacw_capo_nu_poliza AS apolice,
    cce.cacw_cace_nu_certificado AS certificado,
    cce.cacw_nu_endoso AS endoso,
    cce.cacw_came_tp_transac AS tp_transacao,
    cce.cacw_came_cd_motivo AS cd_motivo,
    TO_CHAR(cce.cacw_fe_operacion, 'DD/MM/YYYY') AS data_operacao,
    -- Buscar prêmio da tabela de certificados
    ce.cace_mt_prima_pura AS premio_certificado,
    -- Verificar se existe campo cacw_mt_prima
    cce.cacw_mt_prima AS premio_endoso,
    CASE 
        WHEN ce.cace_mt_prima_pura IS NULL AND cce.cacw_mt_prima IS NULL THEN 'AMBOS NULL'
        WHEN ce.cace_mt_prima_pura IS NULL AND cce.cacw_mt_prima IS NOT NULL THEN 'PREMIO NO ENDOSO'
        WHEN ce.cace_mt_prima_pura IS NOT NULL AND cce.cacw_mt_prima IS NULL THEN 'PREMIO NO CERTIFICADO'
        WHEN ce.cace_mt_prima_pura = cce.cacw_mt_prima THEN 'PREMIOS IGUAIS'
        ELSE 'PREMIOS DIFERENTES'
    END AS diagnostico
FROM nxadm.cart_certificados_endosos cce
LEFT JOIN nxadm.cart_certificados ce 
    ON ce.cace_casu_cd_sucursal = cce.cacw_casu_cd_sucursal
   AND ce.cace_carp_cd_ramo = cce.cacw_carp_cd_ramo
   AND ce.cace_capo_nu_poliza = cce.cacw_capo_nu_poliza
   AND ce.cace_nu_certificado = cce.cacw_cace_nu_certificado
WHERE cce.cacw_carp_cd_ramo = '98'
  AND cce.cacw_casu_cd_sucursal = '1'
  AND cce.cacw_came_tp_transac || cce.cacw_came_cd_motivo = 'E1'
  AND cce.cacw_fe_operacion BETWEEN 
      TRUNC(TO_DATE('14102026', 'ddmmyyyy'))-7
      AND TRUNC(TO_DATE('14102026', 'ddmmyyyy'))
  AND EXISTS (
      SELECT 1
      FROM nxadm.cart_certificados_endosos cce1
      WHERE cce1.cacw_came_tp_transac || cce1.cacw_came_cd_motivo = 'A1'
        AND cce1.cacw_casu_cd_sucursal = cce.cacw_casu_cd_sucursal
        AND cce1.cacw_carp_cd_ramo = cce.cacw_carp_cd_ramo
        AND cce1.cacw_cace_nu_certificado = cce.cacw_cace_nu_certificado
        AND cce1.cacw_capo_nu_poliza = cce.cacw_capo_nu_poliza
        AND cce1.cacw_fe_operacion BETWEEN
            TRUNC(TO_DATE('14102026', 'ddmmyyyy'))-7
            AND TRUNC(TO_DATE('14102026', 'ddmmyyyy'))
  )
ORDER BY cce.cacw_capo_nu_poliza, cce.cacw_cace_nu_certificado;


-- ############################################################################
-- TESTE 3: COMPARAR PRÊMIOS (CERTIFICADO vs ENDOSO)
-- ############################################################################
-- Objetivo: Identificar discrepâncias entre prêmio do certificado e do endoso

SELECT 
    ce.cace_casu_cd_sucursal AS sucursal,
    ce.cace_carp_cd_ramo AS ramo,
    ce.cace_capo_nu_poliza AS apolice,
    ce.cace_nu_certificado AS certificado,
    ce.cace_nu_endoso AS endoso,
    TO_CHAR(ce.cace_mt_prima_pura, '999G999G990D00') AS premio_certificado,
    TO_CHAR(endo.cacw_mt_prima, '999G999G990D00') AS premio_endoso,
    endo.cacw_came_tp_transac AS tp_transacao,
    TO_CHAR(endo.cacw_fe_operacion, 'DD/MM/YYYY HH24:MI:SS') AS data_operacao,
    CASE 
        WHEN ce.cace_mt_prima_pura IS NULL THEN '❌ PREMIO NULL'
        WHEN ce.cace_mt_prima_pura = 0 THEN '⚠️ PREMIO ZERADO'
        WHEN ABS(ce.cace_mt_prima_pura - NVL(endo.cacw_mt_prima, 0)) > 0.01 THEN '⚠️ PREMIO DIVERGENTE'
        ELSE '✅ OK'
    END AS status_premio,
    ABS(ce.cace_mt_prima_pura - NVL(endo.cacw_mt_prima, 0)) AS diferenca
FROM nxadm.cart_certificados ce
INNER JOIN nxadm.cart_certificados_endosos endo
    ON endo.cacw_casu_cd_sucursal = ce.cace_casu_cd_sucursal
   AND endo.cacw_carp_cd_ramo = ce.cace_carp_cd_ramo
   AND endo.cacw_capo_nu_poliza = ce.cace_capo_nu_poliza
   AND endo.cacw_cace_nu_certificado = ce.cace_nu_certificado
   AND endo.cacw_nu_endoso = ce.cace_nu_endoso
WHERE ce.cace_casu_cd_sucursal = '1'
  AND ce.cace_carp_cd_ramo = '98'
  AND endo.cacw_fe_operacion BETWEEN 
      TRUNC(TO_DATE('14102026', 'ddmmyyyy'))-7
      AND TRUNC(TO_DATE('14102026', 'ddmmyyyy'))
  AND (ce.cace_mt_prima_pura IS NULL 
       OR ce.cace_mt_prima_pura = 0 
       OR ABS(ce.cace_mt_prima_pura - NVL(endo.cacw_mt_prima, 0)) > 0.01)
ORDER BY diferenca DESC, ce.cace_capo_nu_poliza;

-- Estatística de divergências
SELECT 
    COUNT(*) AS total_analisado,
    COUNT(CASE WHEN ce.cace_mt_prima_pura IS NULL THEN 1 END) AS qtd_null,
    COUNT(CASE WHEN ce.cace_mt_prima_pura = 0 THEN 1 END) AS qtd_zerado,
    COUNT(CASE WHEN ABS(ce.cace_mt_prima_pura - NVL(endo.cacw_mt_prima, 0)) > 0.01 THEN 1 END) AS qtd_divergente,
    TO_CHAR(SUM(ABS(ce.cace_mt_prima_pura - NVL(endo.cacw_mt_prima, 0))), '999G999G990D00') AS soma_diferencas
FROM nxadm.cart_certificados ce
INNER JOIN nxadm.cart_certificados_endosos endo
    ON endo.cacw_casu_cd_sucursal = ce.cace_casu_cd_sucursal
   AND endo.cacw_carp_cd_ramo = ce.cace_carp_cd_ramo
   AND endo.cacw_capo_nu_poliza = ce.cace_capo_nu_poliza
   AND endo.cacw_cace_nu_certificado = ce.cace_nu_certificado
   AND endo.cacw_nu_endoso = ce.cace_nu_endoso
WHERE ce.cace_casu_cd_sucursal = '1'
  AND ce.cace_carp_cd_ramo = '98'
  AND endo.cacw_fe_operacion BETWEEN 
      TRUNC(TO_DATE('14102026', 'ddmmyyyy'))-7
      AND TRUNC(TO_DATE('14102026', 'ddmmyyyy'));


-- ############################################################################
-- TESTE 4: VERIFICAR ESTRUTURA DAS TABELAS
-- ############################################################################
-- Objetivo: Confirmar quais campos de prêmio existem em cada tabela

-- Verificar colunas de prêmio em CART_CERTIFICADOS
SELECT 
    column_name AS campo,
    data_type AS tipo,
    data_length AS tamanho,
    nullable AS permite_null
FROM all_tab_columns
WHERE table_name = 'CART_CERTIFICADOS'
  AND owner = 'NXADM'
  AND column_name LIKE '%PRIMA%'
ORDER BY column_name;

-- Verificar colunas de prêmio em CART_CERTIFICADOS_ENDOSOS
SELECT 
    column_name AS campo,
    data_type AS tipo,
    data_length AS tamanho,
    nullable AS permite_null
FROM all_tab_columns
WHERE table_name = 'CART_CERTIFICADOS_ENDOSOS'
  AND owner = 'NXADM'
  AND column_name LIKE '%PRIMA%'
ORDER BY column_name;


-- ############################################################################
-- TESTE 5: SIMULAR A QUERY ATUAL DA PROCEDURE (COM PROBLEMA)
-- ############################################################################
-- Objetivo: Reproduzir exatamente o que a procedure está fazendo hoje
-- Este teste vai mostrar o problema em ação

SELECT 
    SUBSTR(CACL.cacn_nm_apellido_razon, 1, 40) AS NOME_SEGURADO,
    CACE.cace_capo_nu_poliza AS APOLICE,
    CACE.cace_nu_certificado AS CERTIFICADO,
    CACE.cace_mt_prima_pura AS PREMIO_ATUAL,  -- ❌ ESTE É O PROBLEMA
    endo.cacw_mt_prima AS PREMIO_ENDOSO,      -- ✅ DEVERIA SER ESTE
    endo.cacw_came_tp_transac AS TP_TRANSACAO,
    CASE 
        WHEN CACE.cace_mt_prima_pura IS NULL OR CACE.cace_mt_prima_pura = 0 THEN '❌ SEM PREMIO'
        ELSE '✅ COM PREMIO'
    END AS STATUS
FROM CART_CERTIFICADOS CACE
INNER JOIN CART_CERTIFICADOS_ENDOSOS endo
    ON endo.cacw_casu_cd_sucursal = CACE.cace_casu_cd_sucursal
   AND endo.cacw_carp_cd_ramo = CACE.cace_carp_cd_ramo
   AND endo.cacw_capo_nu_poliza = CACE.cace_capo_nu_poliza
   AND endo.cacw_cace_nu_certificado = CACE.cace_nu_certificado
   AND endo.cacw_nu_endoso = CACE.cace_nu_endoso
INNER JOIN CART_CLIENTES CACL
    ON CACL.cacn_nu_cedula_rif = CACE.cace_cacn_nu_cedula_rif
   AND CACL.cacn_cd_nacionalidad = CACE.cace_cacn_cd_nacionalidad
WHERE CACE.cace_casu_cd_sucursal = '1'
  AND CACE.cace_carp_cd_ramo = '98'
  AND endo.cacw_fe_operacion BETWEEN 
      TRUNC(TO_DATE('14102026', 'ddmmyyyy'))-7
      AND TRUNC(TO_DATE('14102026', 'ddmmyyyy'))
  AND endo.cacw_came_tp_transac = 'E'  -- Cancelamentos
ORDER BY CACE.cace_capo_nu_poliza, CACE.cace_nu_certificado;


-- ############################################################################
-- TESTE 6: SIMULAR A QUERY CORRIGIDA (COM SOLUÇÃO)
-- ############################################################################
-- Objetivo: Mostrar como ficaria com a correção aplicada

SELECT 
    SUBSTR(CACL.cacn_nm_apellido_razon, 1, 40) AS NOME_SEGURADO,
    CACE.cace_capo_nu_poliza AS APOLICE,
    CACE.cace_nu_certificado AS CERTIFICADO,
    CACE.cace_mt_prima_pura AS PREMIO_CERTIFICADO,
    endo.cacw_mt_prima AS PREMIO_ENDOSO,
    NVL(endo.cacw_mt_prima, CACE.cace_mt_prima_pura) AS PREMIO_CORRIGIDO,  -- ✅ SOLUÇÃO
    endo.cacw_came_tp_transac AS TP_TRANSACAO,
    CASE 
        WHEN NVL(endo.cacw_mt_prima, CACE.cace_mt_prima_pura) IS NULL OR 
             NVL(endo.cacw_mt_prima, CACE.cace_mt_prima_pura) = 0 THEN '❌ SEM PREMIO'
        ELSE '✅ COM PREMIO'
    END AS STATUS
FROM CART_CERTIFICADOS CACE
INNER JOIN CART_CERTIFICADOS_ENDOSOS endo
    ON endo.cacw_casu_cd_sucursal = CACE.cace_casu_cd_sucursal
   AND endo.cacw_carp_cd_ramo = CACE.cace_carp_cd_ramo
   AND endo.cacw_capo_nu_poliza = CACE.cace_capo_nu_poliza
   AND endo.cacw_cace_nu_certificado = CACE.cace_nu_certificado
   AND endo.cacw_nu_endoso = CACE.cace_nu_endoso
INNER JOIN CART_CLIENTES CACL
    ON CACL.cacn_nu_cedula_rif = CACE.cace_cacn_nu_cedula_rif
   AND CACL.cacn_cd_nacionalidad = CACE.cace_cacn_cd_nacionalidad
WHERE CACE.cace_casu_cd_sucursal = '1'
  AND CACE.cace_carp_cd_ramo = '98'
  AND endo.cacw_fe_operacion BETWEEN 
      TRUNC(TO_DATE('14102026', 'ddmmyyyy'))-7
      AND TRUNC(TO_DATE('14102026', 'ddmmyyyy'))
  AND endo.cacw_came_tp_transac = 'E'  -- Cancelamentos
ORDER BY CACE.cace_capo_nu_poliza, CACE.cace_nu_certificado;


-- ############################################################################
-- TESTE 7: ANÁLISE TEMPORAL DOS ENDOSSOS
-- ############################################################################
-- Objetivo: Verificar o histórico de endossos e seus prêmios

SELECT 
    endo.cacw_capo_nu_poliza AS apolice,
    endo.cacw_cace_nu_certificado AS certificado,
    endo.cacw_nu_endoso AS nr_endoso,
    endo.cacw_came_tp_transac AS tipo_trans,
    endo.cacw_came_cd_motivo AS motivo,
    TO_CHAR(endo.cacw_fe_operacion, 'DD/MM/YYYY HH24:MI:SS') AS data_operacao,
    TO_CHAR(endo.cacw_mt_prima, '999G999G990D00') AS premio_endoso,
    DECODE(endo.cacw_came_tp_transac, 
           'E', 'EMISSAO',
           'R', 'RENOVACAO',
           'A', 'CANCELAMENTO',
           'M', 'ENDOSSO',
           'OUTRO') AS descricao
FROM nxadm.cart_certificados_endosos endo
WHERE endo.cacw_casu_cd_sucursal = '1'
  AND endo.cacw_carp_cd_ramo = '98'
  AND endo.cacw_fe_operacion BETWEEN 
      TRUNC(TO_DATE('14102026', 'ddmmyyyy'))-30  -- Últimos 30 dias
      AND TRUNC(TO_DATE('14102026', 'ddmmyyyy'))
ORDER BY endo.cacw_capo_nu_poliza, 
         endo.cacw_cace_nu_certificado, 
         endo.cacw_fe_operacion DESC;


-- ############################################################################
-- RESUMO EXECUTIVO
-- ############################################################################
-- Objetivo: Dashboard com todas as estatísticas relevantes

SELECT 
    'Total Certificados Vigentes' AS metrica,
    TO_CHAR(COUNT(*), '999G999G999') AS valor
FROM CART_CERTIFICADOS 
WHERE cace_st_certificado = 1
  AND cace_casu_cd_sucursal = '1'
  AND cace_carp_cd_ramo = '98'

UNION ALL

SELECT 
    'Certificados sem Prêmio' AS metrica,
    TO_CHAR(COUNT(*), '999G999G999') AS valor
FROM CART_CERTIFICADOS 
WHERE cace_st_certificado = 1
  AND cace_casu_cd_sucursal = '1'
  AND cace_carp_cd_ramo = '98'
  AND (cace_mt_prima_pura IS NULL OR cace_mt_prima_pura = 0)

UNION ALL

SELECT 
    'Cancelamentos na Semana (E1)' AS metrica,
    TO_CHAR(COUNT(*), '999G999G999') AS valor
FROM nxadm.cart_certificados_endosos cce
WHERE cce.cacw_carp_cd_ramo = '98'
  AND cce.cacw_casu_cd_sucursal = '1'
  AND cce.cacw_came_tp_transac || cce.cacw_came_cd_motivo = 'E1'
  AND cce.cacw_fe_operacion BETWEEN 
      TRUNC(TO_DATE('14102026', 'ddmmyyyy'))-7
      AND TRUNC(TO_DATE('14102026', 'ddmmyyyy'))

UNION ALL

SELECT 
    'Ativações na Semana (A1)' AS metrica,
    TO_CHAR(COUNT(*), '999G999G999') AS valor
FROM nxadm.cart_certificados_endosos cce
WHERE cce.cacw_carp_cd_ramo = '98'
  AND cce.cacw_casu_cd_sucursal = '1'
  AND cce.cacw_came_tp_transac || cce.cacw_came_cd_motivo = 'A1'
  AND cce.cacw_fe_operacion BETWEEN 
      TRUNC(TO_DATE('14102026', 'ddmmyyyy'))-7
      AND TRUNC(TO_DATE('14102026', 'ddmmyyyy'))

UNION ALL

SELECT 
    'Soma Total Prêmios (Certificados)' AS metrica,
    TO_CHAR(SUM(NVL(cace_mt_prima_pura, 0)), '999G999G990D00') AS valor
FROM CART_CERTIFICADOS 
WHERE cace_st_certificado = 1
  AND cace_casu_cd_sucursal = '1'
  AND cace_carp_cd_ramo = '98';
