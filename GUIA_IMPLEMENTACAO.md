# 🚀 GUIA DE IMPLEMENTAÇÃO - CORREÇÃO P_RESSEGURO_SEMANAL

## 📌 RESUMO DO PROBLEMA

**Situação:** A procedure P_RESSEGURO_SEMANAL não está trazendo dados no campo PREMIO

**Causa:** O campo PREMIO (linha 135) usa `CACE.cace_mt_prima_pura` que pode estar NULL/ZERO para cancelamentos vindos da tabela CART_CERTIFICADOS_ENDOSOS (adicionados pela USEG-1863)

**Solução:** Utilizar `NVL(endo.cacw_mt_prima, CACE.cace_mt_prima_pura)` para buscar o prêmio do endoso primeiro

---

## ✅ CHECKLIST DE IMPLEMENTAÇÃO

### FASE 1: DIAGNÓSTICO (AMBIENTE DE DESENVOLVIMENTO)

- [ ] **1.1** Executar TESTE 1 para identificar certificados sem prêmio
  ```sql
  -- Ver arquivo: TESTES_P_RESSEGURO_SEMANAL.sql - TESTE 1
  ```

- [ ] **1.2** Executar TESTE 2 para verificar cancelamentos da semana
  ```sql
  -- Ver arquivo: TESTES_P_RESSEGURO_SEMANAL.sql - TESTE 2
  ```

- [ ] **1.3** Executar TESTE 4 para confirmar estrutura das tabelas
  ```sql
  -- Ver arquivo: TESTES_P_RESSEGURO_SEMANAL.sql - TESTE 4
  -- ⚠️ IMPORTANTE: Confirmar se o campo é cacw_mt_prima ou outro nome
  ```

- [ ] **1.4** Documentar resultados dos testes
  ```
  Total certificados sem prêmio: _______
  Total cancelamentos E1: _______
  Nome correto do campo prêmio em CART_CERTIFICADOS_ENDOSOS: _______
  ```

### FASE 2: VALIDAÇÃO DA CORREÇÃO (DESENVOLVIMENTO)

- [ ] **2.1** Ajustar nome do campo na correção (se necessário)
  ```sql
  -- Se o campo não for cacw_mt_prima, ajustar linha 135:
  -- NVL(endo.NOME_CORRETO_DO_CAMPO, CACE.cace_mt_prima_pura)
  ```

- [ ] **2.2** Compilar procedure corrigida em DEV
  ```sql
  -- Ver arquivo: P_RESSEGURO_SEMANAL_CORRIGIDA.prc
  @P_RESSEGURO_SEMANAL_CORRIGIDA.prc
  
  -- Verificar compilação
  SELECT object_name, status, object_type
  FROM user_objects
  WHERE object_name = 'P_RESSEGURO_SEMANAL';
  -- Deve retornar STATUS = 'VALID'
  ```

- [ ] **2.3** Executar procedure em DEV com data de teste
  ```sql
  BEGIN
    P_RESSEGURO_SEMANAL(
      P_ORD          => 546,
      P_DATA         => TO_DATE('14102026', 'ddmmyyyy'),
      P_DIR          => '/home/rector/rectoribm/resseguro/',
      P_ARQ          => 'RESSEGURO_TESTE',
      P_EXT          => '.txt',
      P_CD_SUCURSAL  => '1',
      P_CD_RAMO      => '98',
      P_SUB_ORD      => 1,
      P_LETRA_ORD    => 'C'
    );
  END;
  /
  ```

- [ ] **2.4** Analisar arquivo gerado
  ```bash
  # No servidor, verificar:
  cd /home/rector/rectoribm/resseguro/
  cat RESSEGURO_TESTE_98.txt | head -20
  
  # Verificar se coluna PREMIO tem valores
  cat RESSEGURO_TESTE_98.txt | cut -d';' -f16 | grep -v "PREMIO" | grep -v "^$"
  ```

- [ ] **2.5** Executar TESTE 6 para comparar resultados
  ```sql
  -- Ver arquivo: TESTES_P_RESSEGURO_SEMANAL.sql - TESTE 6
  -- Comparar PREMIO_CERTIFICADO vs PREMIO_CORRIGIDO
  ```

### FASE 3: VALIDAÇÃO DE NEGÓCIO

- [ ] **3.1** Verificar com área de negócio:
  - [ ] Os prêmios estão corretos?
  - [ ] Cancelamentos estão sendo capturados?
  - [ ] Valores batem com sistema origem?

- [ ] **3.2** Executar teste com período maior
  ```sql
  -- Testar com últimos 30 dias para maior volume de dados
  BEGIN
    P_RESSEGURO_SEMANAL(
      P_ORD          => 546,
      P_DATA         => SYSDATE,
      P_DIR          => '/home/rector/rectoribm/resseguro/',
      P_ARQ          => 'RESSEGURO_TESTE_30DIAS',
      P_EXT          => '.txt',
      P_CD_SUCURSAL  => '1',
      P_CD_RAMO      => '98',
      P_SUB_ORD      => 1,
      P_LETRA_ORD    => 'C'
    );
  END;
  /
  ```

### FASE 4: DEPLOY PRODUÇÃO

- [ ] **4.1** Criar backup da procedure atual
  ```sql
  -- Em PRODUÇÃO
  SELECT DBMS_METADATA.GET_DDL('PROCEDURE', 'P_RESSEGURO_SEMANAL', 'NXADM')
  FROM DUAL;
  
  -- Salvar resultado em arquivo:
  -- P_RESSEGURO_SEMANAL_BACKUP_YYYYMMDD.sql
  ```

- [ ] **4.2** Abrir chamado de mudança
  ```
  Título: Correção campo PREMIO - P_RESSEGURO_SEMANAL
  Descrição: [copiar do documento ANALISE_P_RESSEGURO_SEMANAL.md]
  Impacto: Baixo - correção de bug
  Rollback: Restaurar procedure do backup
  ```

- [ ] **4.3** Agendar janela de manutenção
  ```
  Sugestão: Sexta-feira após expediente
  Duração estimada: 15 minutos
  ```

- [ ] **4.4** Executar deploy em PRODUÇÃO
  ```sql
  -- Conectar em PRODUÇÃO como NXADM
  @P_RESSEGURO_SEMANAL_CORRIGIDA.prc
  
  -- Verificar compilação
  SELECT object_name, status, object_type, last_ddl_time
  FROM user_objects
  WHERE object_name = 'P_RESSEGURO_SEMANAL';
  ```

- [ ] **4.5** Testar execução em PRODUÇÃO
  ```sql
  -- Executar com data retroativa (não vai gerar arquivo real)
  BEGIN
    P_RESSEGURO_SEMANAL(
      P_ORD          => 546,
      P_DATA         => TRUNC(SYSDATE) - 7,
      P_DIR          => '/tmp/teste_resseguro/',
      P_ARQ          => 'RESSEGURO_VALIDACAO',
      P_EXT          => '.txt',
      P_CD_SUCURSAL  => '1',
      P_CD_RAMO      => '98',
      P_SUB_ORD      => 1,
      P_LETRA_ORD    => 'C'
    );
  END;
  /
  ```

### FASE 5: MONITORAMENTO PÓS-DEPLOY

- [ ] **5.1** Aguardar próxima execução (Segunda-feira)
  ```
  Data prevista: __/__/____
  Horário: ______
  ```

- [ ] **5.2** Verificar log do Control-M
  ```
  Verificar job: 546
  Status esperado: OK
  ```

- [ ] **5.3** Verificar arquivo gerado
  ```bash
  cd /home/rector/rectoribm/resseguro/
  ls -lh RESSEGURO_98.txt
  
  # Verificar se tem dados na coluna PREMIO
  cat RESSEGURO_98.txt | cut -d';' -f16 | grep -v "PREMIO" | wc -l
  ```

- [ ] **5.4** Executar query de validação
  ```sql
  -- Verificar se ainda há registros sem prêmio
  SELECT COUNT(*) AS registros_sem_premio
  FROM (
      -- [Query do cursor C1 da procedure]
  )
  WHERE PREMIO IS NULL OR PREMIO = 0;
  
  -- Resultado esperado: 0 (zero)
  ```

- [ ] **5.5** Confirmar com área de negócio
  - [ ] Arquivo recebido pelo cliente
  - [ ] Dados estão corretos
  - [ ] Sem reclamações de prêmios faltantes

---

## 📊 CRITÉRIOS DE SUCESSO

### ✅ Indicadores que confirmam sucesso da correção:

1. **Compilação:** Procedure compila sem erros
2. **Execução:** Job executa sem falhas no Control-M
3. **Prêmios:** Campo PREMIO não tem valores NULL ou ZERO
4. **Volume:** Quantidade de registros mantém-se estável
5. **Negócio:** Área de negócio valida os dados

### ❌ Indicadores de falha (exigem rollback):

1. Procedure não compila
2. Job falha na execução
3. Arquivo não é gerado
4. Prêmios ainda estão NULL/ZERO
5. Valores inconsistentes vs sistema origem

---

## 🔄 PLANO DE ROLLBACK

**Se algo der errado, executar:**

```sql
-- 1. Restaurar backup da procedure
@P_RESSEGURO_SEMANAL_BACKUP_YYYYMMDD.sql

-- 2. Verificar compilação
SELECT object_name, status, object_type
FROM user_objects
WHERE object_name = 'P_RESSEGURO_SEMANAL';

-- 3. Testar execução
BEGIN
  P_RESSEGURO_SEMANAL(
    P_ORD          => 546,
    P_DATA         => SYSDATE,
    P_DIR          => '/tmp/teste_rollback/',
    P_ARQ          => 'RESSEGURO_ROLLBACK',
    P_EXT          => '.txt',
    P_CD_SUCURSAL  => '1',
    P_CD_RAMO      => '98',
    P_SUB_ORD      => 1,
    P_LETRA_ORD    => 'C'
  );
END;
/

-- 4. Comunicar área de negócio sobre rollback
```

---

## 📝 PONTOS DE ATENÇÃO

### ⚠️ CRÍTICO

1. **Confirmar nome do campo:** Executar TESTE 4 para confirmar se é `cacw_mt_prima`
2. **Backup obrigatório:** Sempre fazer backup antes do deploy
3. **Teste em DEV:** Nunca fazer deploy sem testar em desenvolvimento
4. **Janela de mudança:** Agendar horário de baixo movimento

### ℹ️ IMPORTANTE

1. **Logs:** Manter logs de todas as execuções para rastreabilidade
2. **Documentação:** Atualizar wiki/confluence com a mudança
3. **Comunicação:** Avisar stakeholders sobre a correção
4. **Monitoramento:** Acompanhar primeiras 3 execuções após deploy

---

## 📞 CONTATOS

**Em caso de dúvida ou problema:**

- Desenvolvedor responsável: Claudio
- Área de negócio: _________________
- DBA: _________________
- Gerente de projetos: _________________

---

## 📅 CRONOGRAMA SUGERIDO

| Fase | Atividade | Responsável | Prazo |
|------|-----------|-------------|-------|
| 1 | Diagnóstico em DEV | Claudio | Dia 1 |
| 2 | Validação da correção | Claudio | Dia 1-2 |
| 3 | Validação de negócio | Área de negócio | Dia 2-3 |
| 4 | Deploy em PROD | Claudio + DBA | Dia 4 |
| 5 | Monitoramento pós-deploy | Claudio | Dia 5-15 |

**Prazo total estimado:** 2 semanas (incluindo monitoramento)

---

## ✍️ ASSINATURAS

### Desenvolvimento
- [ ] Claudio - Oracle PL/SQL Developer - Data: ___/___/___

### Aprovação
- [ ] DBA - Data: ___/___/___
- [ ] Coordenador de Desenvolvimento - Data: ___/___/___
- [ ] Área de Negócio - Data: ___/___/___

---

**Versão do Documento:** 1.0  
**Data de Criação:** 15/01/2025  
**Última Atualização:** 15/01/2025
