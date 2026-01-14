# 🔍 ANÁLISE DA PROCEDURE P_RESSEGURO_SEMANAL
## Problema: Campo PREMIO não traz dados

---

## 📋 RESUMO EXECUTIVO

**Problema Identificado:** O campo PREMIO (linha 135) está retornando NULL ou valores zerados para registros vindos de cancelamentos na mesma semana.

**Causa Raiz:** A alteração USEG-1863 adicionou um UNION ALL que busca cancelamentos da tabela `CART_CERTIFICADOS_ENDOSOS`, mas o cursor C1 continua buscando o prêmio da tabela `CART_CERTIFICADOS` (CACE), que pode não ter o valor correto para endossos de cancelamento.

**Impacto:** Processos executados toda segunda-feira podem gerar arquivos com o campo PREMIO vazio para alguns certificados.

---

## 🎯 ANÁLISE DETALHADA

### 1. Estrutura do Cursor C_VIG (linhas 59-100)

```sql
-- PRIMEIRA PARTE: Certificados Vigentes
SELECT ce.cace_casu_cd_sucursal, 
       ce.cace_carp_cd_ramo, 
       ce.cace_capo_nu_poliza, 
       ce.cace_nu_certificado
FROM CART_CERTIFICADOS ce
WHERE ce.cace_st_certificado = 1
  AND ce.cace_fe_hasta > TRUNC(P_DATA)
  AND ce.cace_casu_cd_sucursal = P_CD_SUCURSAL
  AND ce.cace_carp_cd_ramo = P_CD_RAMO
  ...

UNION ALL  -- ⚠️ USEG-1863

-- SEGUNDA PARTE: Cancelamentos da Semana
SELECT cce.cacw_casu_cd_sucursal,
       cce.cacw_carp_cd_ramo,
       cce.cacw_capo_nu_poliza,
       cce.cacw_cace_nu_certificado
FROM nxadm.cart_certificados_endosos cce
WHERE cce.cacw_came_tp_transac || cce.cacw_came_cd_motivo = 'E1'  -- Cancelamento
  AND cce.cacw_fe_operacion BETWEEN TRUNC(P_DATA)-7 AND TRUNC(P_DATA)
```

### 2. Problema no Cursor C1 (linha 135)

```sql
CACE.cace_mt_prima_pura  PREMIO,  -- ❌ PROBLEMA AQUI!
```

**Por que está errado?**

1. **Para certificados vigentes** (primeira parte do UNION ALL):
   - ✅ Funciona corretamente
   - A tabela CART_CERTIFICADOS (CACE) tem o JOIN correto
   - Campo `cace_mt_prima_pura` contém o valor do prêmio

2. **Para cancelamentos** (segunda parte do UNION ALL - USEG-1863):
   - ❌ Pode retornar NULL ou ZERO
   - O registro vem de `CART_CERTIFICADOS_ENDOSOS`
   - Mas o prêmio está sendo buscado de `CART_CERTIFICADOS.cace_mt_prima_pura`
   - Para endossos de cancelamento (E1), o campo `cace_mt_prima_pura` pode estar:
     * Zerado (cancelamento total)
     * Desatualizado (não reflete o valor do endoso)
     * NULL

---

## 🧪 SCRIPTS DE TESTE

### Teste 1: Verificar Certificados com PREMIO NULL

```sql
-- Identifica certificados que deveriam ter prêmio mas estão NULL
SELECT 
    ce.cace_casu_cd_sucursal,
    ce.cace_carp_cd_ramo,
    ce.cace_capo_nu_poliza,
    ce.cace_nu_certificado,
    ce.cace_mt_prima_pura AS premio_certificado,
    ce.cace_st_certificado,
    ce.cace_fe_desde,
    ce.cace_fe_hasta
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
  );
```

### Teste 2: Verificar Cancelamentos da Semana (USEG-1863)

```sql
-- Verifica os cancelamentos E1 que estão sendo capturados
SELECT 
    cce.cacw_casu_cd_sucursal,
    cce.cacw_carp_cd_ramo,
    cce.cacw_capo_nu_poliza,
    cce.cacw_cace_nu_certificado,
    cce.cacw_nu_endoso,
    cce.cacw_came_tp_transac,
    cce.cacw_came_cd_motivo,
    cce.cacw_fe_operacion,
    -- Buscar prêmio da tabela de certificados
    ce.cace_mt_prima_pura AS premio_certificado,
    -- Buscar prêmio do endoso
    cce.cacw_mt_prima AS premio_endoso  -- ⚠️ VERIFICAR SE EXISTE ESTE CAMPO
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
  );
```

### Teste 3: Comparar Prêmios (Certificado x Endoso)

```sql
-- Identifica discrepâncias entre prêmio do certificado e do endoso
SELECT 
    ce.cace_casu_cd_sucursal,
    ce.cace_carp_cd_ramo,
    ce.cace_capo_nu_poliza,
    ce.cace_nu_certificado,
    ce.cace_nu_endoso,
    ce.cace_mt_prima_pura AS premio_certificado,
    endo.cacw_mt_prima AS premio_endoso,
    endo.cacw_came_tp_transac,
    endo.cacw_fe_operacion,
    CASE 
        WHEN ce.cace_mt_prima_pura IS NULL THEN 'PREMIO NULL'
        WHEN ce.cace_mt_prima_pura = 0 THEN 'PREMIO ZERADO'
        WHEN ce.cace_mt_prima_pura != NVL(endo.cacw_mt_prima, 0) THEN 'PREMIO DIVERGENTE'
        ELSE 'OK'
    END AS status_premio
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
       OR ce.cace_mt_prima_pura != NVL(endo.cacw_mt_prima, 0));
```

### Teste 4: Verificar Estrutura das Tabelas

```sql
-- Verificar colunas de prêmio em CART_CERTIFICADOS
SELECT column_name, data_type, data_length, nullable
FROM all_tab_columns
WHERE table_name = 'CART_CERTIFICADOS'
  AND owner = 'NXADM'
  AND column_name LIKE '%PRIMA%'
ORDER BY column_name;

-- Verificar colunas de prêmio em CART_CERTIFICADOS_ENDOSOS
SELECT column_name, data_type, data_length, nullable
FROM all_tab_columns
WHERE table_name = 'CART_CERTIFICADOS_ENDOSOS'
  AND owner = 'NXADM'
  AND column_name LIKE '%PRIMA%'
ORDER BY column_name;
```

---

## 🔧 SOLUÇÕES PROPOSTAS

### Solução 1: BUSCAR PRÊMIO DO ENDOSO (RECOMENDADA)

Modificar a linha 135 para buscar o prêmio também da tabela de endossos:

```sql
-- ANTES (linha 135):
CACE.cace_mt_prima_pura  PREMIO,

-- DEPOIS:
NVL(endo.cacw_mt_prima, CACE.cace_mt_prima_pura) PREMIO,
```

**Vantagem:** Captura o prêmio correto do endoso quando existe, senão usa o do certificado.

### Solução 2: USAR COALESCE COM MÚLTIPLAS FONTES

```sql
-- Buscar prêmio em ordem de prioridade
COALESCE(
    endo.cacw_mt_prima,           -- Prêmio do endoso atual
    CACE.cace_mt_prima_pura,      -- Prêmio do certificado
    CACE.cace_mt_prima_total,     -- Prêmio total alternativo
    0                              -- Default 0 se nenhum encontrado
) PREMIO,
```

### Solução 3: SUBQUERY PARA BUSCAR PRÊMIO DO ÚLTIMO ENDOSO

```sql
-- Buscar o prêmio mais recente
NVL(
    (SELECT MAX(e.cacw_mt_prima)
     FROM nxadm.cart_certificados_endosos e
     WHERE e.cacw_casu_cd_sucursal = CACE.cace_casu_cd_sucursal
       AND e.cacw_carp_cd_ramo = CACE.cace_carp_cd_ramo
       AND e.cacw_capo_nu_poliza = CACE.cace_capo_nu_poliza
       AND e.cacw_cace_nu_certificado = CACE.cace_nu_certificado
       AND e.cacw_nu_endoso = CACE.cace_nu_endoso),
    CACE.cace_mt_prima_pura
) PREMIO,
```

---

## 📝 CORREÇÃO COMPLETA DA PROCEDURE

### Trecho Corrigido (linhas 134-136):

```sql
-- VERSÃO ORIGINAL (PROBLEMA)
CACE.cace_fe_suscripcion                                PRIMEIRA_VIGENCIA,
CACE.cace_mt_prima_pura                                 PREMIO,
capu.capu_cd_agrupamento                           AGRUPAMENTO

-- VERSÃO CORRIGIDA (SOLUÇÃO 1)
CACE.cace_fe_suscripcion                                     PRIMEIRA_VIGENCIA,
NVL(endo.cacw_mt_prima, CACE.cace_mt_prima_pura)            PREMIO,
capu.capu_cd_agrupamento                                     AGRUPAMENTO
```

---

## 🚨 PONTOS DE ATENÇÃO

### 1. Validar Nome do Campo em CART_CERTIFICADOS_ENDOSOS
Antes de aplicar a correção, verificar se o campo correto é:
- `cacw_mt_prima`
- `cacw_mt_prima_pura`
- `cacw_mt_prima_total`
- Outro campo de prêmio

### 2. Testar Comportamento de Cancelamentos
Os cancelamentos (E1) podem ter:
- Prêmio negativo (estorno)
- Prêmio zerado
- Prêmio proporcional

### 3. Impacto da Alteração USEG-1863
A alteração adicionou:
- Busca de cancelamentos da mesma semana (E1)
- Verificação de ativações na mesma semana (A1)
- Período de 7 dias retroativos

### 4. Verificar Outros Campos do Endoso
Além do prêmio, verificar se outros campos do endoso deveriam ser usados:
- `cacw_fe_desde` (data início do endoso)
- `cacw_fe_hasta` (data fim do endoso)
- `cacw_mt_suma_asegurada` (soma segurada do endoso)

---

## 📊 QUERIES DE VALIDAÇÃO PÓS-CORREÇÃO

### Validação 1: Verificar se todos os registros têm PREMIO

```sql
-- Após correção, executar para verificar se ainda há registros sem prêmio
SELECT COUNT(*) AS registros_sem_premio
FROM (
    -- [COLOCAR AQUI O SELECT COMPLETO DO CURSOR C1 CORRIGIDO]
)
WHERE PREMIO IS NULL OR PREMIO = 0;
```

### Validação 2: Comparar Resultados Antes x Depois

```sql
-- Executar a procedure com e sem correção em ambiente de teste
-- Comparar os arquivos gerados

-- Query de comparação
SELECT 
    'ANTES_CORRECAO' AS versao,
    COUNT(*) AS total_registros,
    COUNT(CASE WHEN premio IS NULL OR premio = 0 THEN 1 END) AS registros_sem_premio,
    SUM(NVL(premio, 0)) AS soma_total_premios
FROM tabela_resultado_antes

UNION ALL

SELECT 
    'DEPOIS_CORRECAO' AS versao,
    COUNT(*) AS total_registros,
    COUNT(CASE WHEN premio IS NULL OR premio = 0 THEN 1 END) AS registros_sem_premio,
    SUM(NVL(premio, 0)) AS soma_total_premios
FROM tabela_resultado_depois;
```

---

## 🎯 RECOMENDAÇÕES

1. **URGENTE:** Aplicar a **Solução 1** (mais simples e efetiva)

2. **TESTAR:** Executar os scripts de teste em ambiente de desenvolvimento

3. **VALIDAR:** Confirmar o nome exato do campo de prêmio em CART_CERTIFICADOS_ENDOSOS

4. **DOCUMENTAR:** Adicionar comentário na procedure explicando a correção

5. **MONITORAR:** Após implantação, acompanhar as próximas execuções semanais

---

## 📅 EXEMPLO DE COMENTÁRIO PARA ADICIONAR NA PROCEDURE

```sql
----------------------------------------------------------------------------------------------
-- |DATA...........: 15-01-2025                                                            |--
-- |VERSAO.........: 2.1                                                                   |--
-- |RESPONSAVEL....: Claudio                                                               |--
-- |CHAMADO/DEMANDA: CORREÇÃO CAMPO PREMIO                                                 |--
-- |DESCRICAO......: Correção no campo PREMIO para cancelamentos da mesma semana          |--
-- | ..............: Utiliza prêmio do endoso quando disponível (NVL)                     |--
-- | ..............: Resolve problema onde CACE.cace_mt_prima_pura retornava NULL/ZERO    |--
-- | ..............: para registros vindos de CART_CERTIFICADOS_ENDOSOS (USEG-1863)       |--
----------------------------------------------------------------------------------------------
```

---

## ✅ CHECKLIST DE IMPLEMENTAÇÃO

- [ ] Executar Teste 1 (Certificados com PREMIO NULL)
- [ ] Executar Teste 2 (Cancelamentos da Semana)
- [ ] Executar Teste 3 (Comparar Prêmios)
- [ ] Executar Teste 4 (Verificar Estrutura das Tabelas)
- [ ] Confirmar nome do campo de prêmio em CART_CERTIFICADOS_ENDOSOS
- [ ] Aplicar correção na linha 135
- [ ] Adicionar comentário de versionamento
- [ ] Compilar procedure
- [ ] Testar em ambiente de desenvolvimento
- [ ] Validar resultados
- [ ] Aprovar para produção
- [ ] Deploy em produção
- [ ] Monitorar execução na próxima segunda-feira

---

**Preparado por:** Claudio - Analista Oracle PL/SQL  
**Data:** 15/01/2025  
**Versão do Documento:** 1.0
