CREATE OR REPLACE PROCEDURE P_RESSEGURO_SEMANAL ( P_ORD IN NUMBER DEFAULT 540
                                                 ,P_DATA        IN DATE
                                                 ,P_DIR         IN VARCHAR2 DEFAULT '/home/rector/eventuais'
                                                 ,P_ARQ         IN VARCHAR2 DEFAULT 'RESSEGURO'
                                                 ,P_EXT         IN VARCHAR2 DEFAULT '.txt'
                                                 ,P_CD_SUCURSAL IN CART_CERTIFICADOS.CACE_CASU_CD_SUCURSAL%TYPE
                                                 ,P_CD_RAMO     IN CART_CERTIFICADOS.CACE_CARP_CD_RAMO%TYPE
                                                 ,P_SUB_ORD     IN NUMBER   DEFAULT 1
                                               ,P_LETRA_ORD   IN VARCHAR2 DEFAULT 'C' ) IS
  ----------------------------------------------------------------------------------------------
  --|                            DESCRICAO DAS ALTERACOES                                    |--
  ----------------------------------------------------------------------------------------------
  -- |DATA...........: 15-01-2025                                                            |--
  -- |VERSAO.........: 2.1                                                                   |--
  -- |RESPONSAVEL....: Claudio                                                               |--
  -- |CHAMADO/DEMANDA: CORREÇÃO CAMPO PREMIO                                                 |--
  -- |DESCRICAO......: Correção no campo PREMIO para cancelamentos da mesma semana          |--
  -- | ..............: Utiliza prêmio do endoso quando disponível (NVL)                     |--
  -- | ..............: Resolve problema onde CACE.cace_mt_prima_pura retornava NULL/ZERO    |--
  -- | ..............: para registros vindos de CART_CERTIFICADOS_ENDOSOS (USEG-1863)       |--
  -- | ALTERAÇÃO.....: LINHA 135 - NVL(endo.cacw_mt_prima, CACE.cace_mt_prima_pura)        |--
  ----------------------------------------------------------------------------------------------
  -- |DATA...........: 19-09-2024                                                            |--
  -- |VERSAO.........: 2.0                                                                   |--
  -- |RESPONSAVEL....: Denis Ferreira                                                        |--
  -- |CHAMADO/DEMANDA: PLURIANUAL_MVP2-USEG-1863                                             |--
  -- |DESCRICAO......: Correção no relatório de Resseguro – IS ramo                          |--
  -- | ..............: add regra para recuperar cancelamentos na mesma semana                |--
  -- | ID alteracao  : USEG-1863                                                             |--
  ----------------------------------------------------------------------------------------------
  -- |DATA...........: 13-09-2024                                                            |--
  -- |VERSAO.........: 2.0                                                                   |--
  -- |RESPONSAVEL....: Denis Ferreira                                                        |--
  -- |CHAMADO/DEMANDA: PLURIANUAL_MVP2-USEG-1862                                             |--
  -- |DESCRICAO......: Correção no relatório de Resseguro – IS ramo                          |--
  -- | ..............: Tabela que traz campo IS distinta, tela referancia (CARF30680)        |--
  -- | ID alteracao  : USEG-1862                                                             |--
  ----------------------------------------------------------------------------------------------
  -- |DATA...........: 17-04-2012                                                            |--
  -- |VERSAO.........: 2.0                                                                   |--
  -- |RESPONSAVEL....: Felipe Marques Simes                                                  |--
  -- |CHAMADO/DEMANDA: Incluso na malha batch                                                |--
  -- |DESCRICAO......: Ajuste nas datas do cursor C1 e correo da hint do cursor C_VIG        |--
  ----------------------------------------------------------------------------------------------
  -- |DATA...........: 16-03-2012                                                            |--
  -- |VERSAO.........: 1.0                                                                   |--
  -- |RESPONSAVEL....: Felipe Marques Simes                                                  |--
  -- |CHAMADO/DEMANDA: Incluso na malha batch                                                |--
  -- |DESCRICAO......: Criacao do arquivo de Resseguro Semanal                               |--
  ----------------------------------------------------------------------------------------------
  --

  --
  fInFile1             UTL_FILE.FILE_TYPE;
  sVaLinha             VARCHAR2(4000);
  v_cmd                NUMBER;
  --
  V_CONT_TOTAL_PROCESSADO NUMBER := 0;
  --
BEGIN
  --
  fInFile1  := UTL_FILE.FOPEN(P_DIR,P_ARQ||'_'||TO_CHAR(P_CD_RAMO)||P_EXT,'W');
  --
  v_cmd  := 1;
  --
  sVaLinha :=  'NOME'||';'||'CPF'||';'||'DT_NASCIMENTO'||';'||'RAMO'||';'||'APOLICE'||';'||'CERTIFICADO'||';'||'PRODUTO'||' ;'||'INICIO_VIGENCIA'||';'||'DS_COBERTURA'||';'||'VALOR_COBERTURA'||';'||'CONJUGE'||';'||'ENDOSSO'||';'||'TP_TRANSACAO'||';'||'DESCR_TRANS'||';'||'PRIMEIRA_VIGENCIA'||';'||'PREMIO'||';';
  UTL_FILE.PUT_LINE(fInFile1, sVaLinha);
  --
  FOR C_VIG IN (SELECT /*+ index(ce,CACE_PK)*/
                        ce.cace_casu_cd_sucursal, ce.cace_carp_cd_ramo, ce.cace_capo_nu_poliza, ce.cace_nu_certificado
                   FROM CART_CERTIFICADOS ce
                  WHERE ce.cace_st_certificado   = 1
                    AND ce.cace_fe_hasta         > TRUNC(P_DATA)
                    AND ce.cace_casu_cd_sucursal = P_CD_SUCURSAL
                    AND ce.cace_carp_cd_ramo     = P_CD_RAMO
                    AND ce.cace_nu_certificado   > 0
                    AND NOT EXISTS (SELECT 1
                                      FROM BATB_XML bx
                                     WHERE bx.bxml_casu_cd_sucursal = ce.CACE_CASU_CD_SUCURSAL
                                       AND bx.bxml_carp_cd_ramo     = ce.CACE_CARP_CD_RAMO
                                       AND bx.bxml_capo_nu_poliza   = ce.CACE_CAPO_NU_POLIZA
                                       AND bx.bxml_tag              = '<TIPO_APOLICE>'
                                       AND UPPER(bx.bxml_valor)     = 'FINANCEIRA')
                union all --USEG-1863
                select cce.cacw_casu_cd_sucursal,
                       cce.cacw_carp_cd_ramo,
                       cce.cacw_capo_nu_poliza,
                       cce.cacw_cace_nu_certificado
                  from nxadm.cart_certificados_endosos cce
                 where cce.cacw_carp_cd_ramo = P_CD_RAMO
                   and cce.cacw_casu_cd_sucursal = P_CD_SUCURSAL
                   and cce.cacw_came_tp_transac || cce.cacw_came_cd_motivo = 'E1'
                   and cce.cacw_fe_operacion between 
                       TRUNC(P_DATA)-7
                       and
                       TRUNC(P_DATA)
                   and exists
                 (select 1
                          from nxadm.cart_certificados_endosos cce1
                         where cce1.cacw_came_tp_transac || cce1.cacw_came_cd_motivo = 'A1'
                           and cce1.cacw_casu_cd_sucursal = cce.cacw_casu_cd_sucursal
                           and cce1.cacw_carp_cd_ramo = cce.cacw_carp_cd_ramo
                           and cce1.cacw_cace_nu_certificado = cce.cacw_cace_nu_certificado
                           and cce1.cacw_capo_nu_poliza = cce.cacw_capo_nu_poliza
                           and cce1.cacw_fe_operacion between
                               TRUNC(P_DATA)-7
                               and
                               TRUNC(P_DATA)
                           )
                )
  LOOP
  --
    FOR C1 IN (SELECT /*+ rule */
                      DISTINCT
                      SUBSTR(CACL.cacn_nm_apellido_razon, 1, 40)              NOME_SEGURADO,
                      CACL.cacn_cuit                                          CPF_CNPJ,
                      CACL.cacn_fe_nacimiento                                 DT_NASCIMENTO,
                      CACE.cace_carp_cd_ramo                                  RAMO,
                      ENDO.cacw_capu_cd_producto                              PRODUTO,
                      CACE.cace_capo_nu_poliza                                APOLICE,
                      CACE.cace_nu_certificado                                CERTIFICADO,
                      CACE.cace_fe_desde                                      INICIO_VIGENCIA,
                      cob.cacb_de_cobertura                                   DS_COBERTURA,
                      TO_CHAR(NVL(cob.CARC_MT_SUMA_ASEGURADA,0)*100,'9999999999999990,00') VALOR_COBERTURA,
                      NVL((SELECT 'S'
                             FROM  CART_RIESGOS_CUBIERTOS e
                            WHERE  e.carc_casu_cd_sucursal     = CACE.cace_casu_cd_sucursal
                              AND  e.carc_carp_cd_ramo         = CACE.cace_carp_cd_ramo
                              AND  e.carc_capo_nu_poliza       = CACE.cace_capo_nu_poliza
                              AND  e.carc_cace_nu_certificado  = CACE.cace_nu_certificado
                              AND  e.carc_nu_endoso            = CACE.cace_nu_endoso
                              AND  e.carc_nu_asegurado         = 2
                              AND  e.carc_mt_suma_asegurada    > 0
                              AND  ROWNUM                    = 1), 'N')  CONJUGE,
                      endo.cacw_nu_endoso                                NRO_ENDOSSO,
                      endo.cacw_came_tp_transac                          TP_TRANSACAO,
                      DECODE(endo.cacw_came_tp_transac,'E','EMISSAO',
                                                       'R','RENOVACAO',
                                                       'A','CANCELAMENTO',
                                                       'M','ENDOSSO',
                                                       'N','ALAVANCAGEM',
                                                       'H','REABILITACAO',
                                                           'OUTROS')     DESCR_TRANS,
                      CACE.cace_fe_suscripcion                                PRIMEIRA_VIGENCIA,
                      -- ############################################################
                      -- CORREÇÃO APLICADA: Utiliza prêmio do endoso quando disponível
                      -- Se o prêmio do endoso (cacw_mt_prima) for NULL, usa o prêmio 
                      -- do certificado (cace_mt_prima_pura)
                      -- ############################################################
                      NVL(endo.cacw_mt_prima, CACE.cace_mt_prima_pura)        PREMIO,
                      capu.capu_cd_agrupamento                           AGRUPAMENTO
                 FROM CRET_PRODUTOS_DATOS        CPD,
                      (SELECT (SELECT B.CACB_DE_COBERTURA
                                 FROM CART_COBERTURAS B
                                WHERE B.CACB_CARB_GRP_RAMO = A.CAPF_CARB_GRP_RAMO
                                  AND B.CACB_CARB_CD_RAMO  = A.CAPF_CARB_CD_RAMO
                                  AND B.CACB_CD_COBERTURA  = A.CAPF_CACB_CD_COBERTURA) CACB_DE_COBERTURA,
                               D.CACK_CACB_CD_COBERTURA,
                               D.CACW_CASU_CD_SUCURSAL,
                               D.CACW_CARP_CD_RAMO,
                               D.CACW_CAPO_NU_POLIZA,
                               D.CACW_CACE_NU_CERTIFICADO,
                               D.CARC_MT_SUMA_ASEGURADA,
                               D.CACW_NU_ENDOSO
                          FROM CART_PRODUCTOS_COBERTURAS   A,
                              (SELECT  NXADM.CART_CERTIFICADOS_ENDOSOS.CACW_CAPJ_CD_SUCURSAL,
                                       NXADM.CART_CERTIFICADOS_ENDOSOS.CACW_CABA_CD_BANCO,
                                       NXADM.CART_CERTIFICADOS_ENDOSOS.CACW_CAZB_NU_COTIZACION,
                                       NXADM.CART_CERTIFICADOS_ENDOSOS.CACW_CAZB_NU_CONSECUTIVO,
                                       NXADM.CART_CERTIFICADOS_ENDOSOS.CACW_FE_DESDE,
                                       NXADM.CART_CERTIFICADOS_ENDOSOS.CACW_CARP_CD_RAMO,
                                       NXADM.CART_CERTIFICADOS_ENDOSOS.CACW_CAPU_CD_PRODUCTO,
                                       --Circular 395
                                       NXADM.CART_COTIZA_COBERTURAS.CACK_CARB_GRP_RAMO,
                                       NXADM.CART_COTIZA_COBERTURAS.CACK_CARB_CD_RAMO,
                                       --
                                       NXADM.CART_COTIZA_COBERTURAS.CACK_CD_BIEN_ASEG,
                                       NXADM.CART_COTIZA_COBERTURAS.CACK_CACB_CD_COBERTURA,
                                       crc.CARC_MT_SUMA_ASEGURADA,--NXADM.CART_COTIZA_COBERTURAS.CACK_MT_SUMA_ASEGURADA, --USEG-1862
                                       NXADM.CART_COTIZA_COBERTURAS.CACK_CAPF_FE_EFECTIVA,

                                       NXADM.CART_CERTIFICADOS_ENDOSOS.CACW_CASU_CD_SUCURSAL,
                                       NXADM.CART_CERTIFICADOS_ENDOSOS.CACW_CAPO_NU_POLIZA,
                                       NXADM.CART_CERTIFICADOS_ENDOSOS.CACW_CACE_NU_CERTIFICADO,
                                       NXADM.CART_CERTIFICADOS_ENDOSOS.CACW_NU_ENDOSO

                                 FROM  NXADM.CART_COTIZA_COBERTURAS,
                                       NXADM.CART_CERTIFICADOS_ENDOSOS,
                                       NXADM.CART_PRODUCTOS_COBERTURAS,
                                       NXADM.CART_CERTIFICADOS t,
                                       nxadm.carh_riesgos_cubiertos crc  --USEG-1862

                                WHERE  T.CACE_CASU_CD_SUCURSAL  = C_VIG.CACE_CASU_CD_SUCURSAL  AND
                                       T.CACE_CARP_CD_RAMO      = C_VIG.CACE_CARP_CD_RAMO      AND
                                       T.CACE_CAPO_NU_POLIZA    = C_VIG.CACE_CAPO_NU_POLIZA    AND
                                       T.CACE_NU_CERTIFICADO    = C_VIG.CACE_NU_CERTIFICADO    AND
                                       CACW_CASU_CD_SUCURSAL    = CACE_CASU_CD_SUCURSAL        AND
                                       CACW_CARP_CD_RAMO        = CACE_CARP_CD_RAMO            AND
                                       CACW_CAPO_NU_POLIZA      = CACE_CAPO_NU_POLIZA          AND
                                       CACW_CACE_NU_CERTIFICADO = CACE_NU_CERTIFICADO          AND
                                       CACW_NU_ENDOSO           = CACE_NU_ENDOSO               AND
                                       CACK_CAPJ_CD_SUCURSAL    = CACW_CAPJ_CD_SUCURSAL        AND
                                       CACK_CABA_CD_BANCO       = CACW_CABA_CD_BANCO           AND
                                       CACK_CAZB_NU_COTIZACION  = CACW_CAZB_NU_COTIZACION      AND
                                       CACK_CAZB_NU_CONSECUTIVO = CACW_CAZB_NU_CONSECUTIVO     AND
                                       CAPF_CARP_CD_RAMO        = CACW_CARP_CD_RAMO            AND
                                       CAPF_CAPU_CD_PRODUCTO    = CACW_CAPU_CD_PRODUCTO        AND
                                       CAPF_CD_BIEN_ASEG        = CACK_CD_BIEN_ASEG            AND
                                       --Circular 395
                                       CAPF_CARB_GRP_RAMO       = CACK_CARB_GRP_RAMO           AND
                                       CAPF_CARB_CD_RAMO        = CACK_CARB_CD_RAMO            AND
                                       --
                                       CAPF_CACB_CD_COBERTURA   = CACK_CACB_CD_COBERTURA       AND
                                       CAPF_FE_EFECTIVA       = CACK_CAPF_FE_EFECTIVA          AND
                                       CACK_MT_SUMA_ASEGURADA > 0
                                       and  crc.carc_casu_cd_sucursal     = cace_casu_cd_sucursal  --USEG-1862 INI
                                       AND  crc.carc_carp_cd_ramo         = cace_carp_cd_ramo
                                       AND  crc.carc_capo_nu_poliza       = cace_capo_nu_poliza
                                       AND  crc.carc_cace_nu_certificado  = cace_nu_certificado
                                       AND  crc.carc_nu_endoso            = cace_nu_endoso
                                       and  crc.carc_cacb_cd_cobertura    = CACK_CACB_CD_COBERTURA -- USEG-1862 FIM
                                       ) D
                         WHERE A.CAPF_CARP_CD_RAMO       =D.CACW_CARP_CD_RAMO
                           AND A.CAPF_CAPU_CD_PRODUCTO   =D.CACW_CAPU_CD_PRODUCTO
                           AND A.CAPF_CD_BIEN_ASEG       =D.CACK_CD_BIEN_ASEG
                           AND A.CAPF_CARB_GRP_RAMO      =D.CACK_CARB_GRP_RAMO
                           AND A.CAPF_CARB_CD_RAMO       =D.CACK_CARB_CD_RAMO
                           AND A.CAPF_FE_EFECTIVA        =D.CACK_CAPF_FE_EFECTIVA
                           AND A.CAPF_CACB_CD_COBERTURA  =D.CACK_CACB_CD_COBERTURA)    COB,
                      CART_CERTIFICADOS_ENDOSOS  ENDO,
                      CART_CLIENTES              CACL,
                      CART_CERTIFICADOS          CACE,
                      CART_PRODUCTOS             CAPU
                WHERE CPD.crpd_crcd_cd_dato(+)          =  93101  -- pergunta conjuge - S/N
                  AND CPD.crpd_nu_endoso(+)             =  CACE.cace_nu_endoso
                  AND CPD.crpd_cace_nu_certificado(+)   =  CACE.cace_nu_certificado
                  AND CPD.crpd_capo_nu_poliza(+)        =  CACE.cace_capo_nu_poliza
                  AND CPD.crpd_carp_cd_ramo(+)          =  CACE.cace_carp_cd_ramo
                  AND CPD.crpd_casu_cd_sucursal(+)      =  CACE.cace_casu_cd_sucursal
                  AND cob.cacw_nu_endoso            =  CACE.cace_nu_endoso
                  AND cob.cacw_cace_nu_certificado  =  CACE.cace_nu_certificado
                  AND cob.cacw_capo_nu_poliza       =  CACE.cace_capo_nu_poliza
                  AND cob.cacw_carp_cd_ramo         =  CACE.cace_carp_cd_ramo
                  AND cob.cacw_casu_cd_sucursal     =  CACE.cace_casu_cd_sucursal
                  AND endo.cacw_nu_endoso           =  CACE.cace_nu_endoso
                  AND endo.cacw_cace_nu_certificado =  CACE.cace_nu_certificado
                  AND endo.cacw_capo_nu_poliza      =  CACE.cace_capo_nu_poliza
                  AND endo.cacw_carp_cd_ramo        =  CACE.cace_carp_cd_ramo
                  AND endo.cacw_casu_cd_sucursal    =  CACE.cace_casu_cd_sucursal
                  AND CACL.cacn_nu_cedula_rif            =  CACE.cace_cacn_nu_cedula_rif
                  AND CACL.cacn_cd_nacionalidad          =  CACE.cace_cacn_cd_nacionalidad
                  AND CACE.cace_mt_suma_asegurada        >  0
                  AND trunc(CACE.cace_fe_suscripcion)    <  SYSDATE
                  AND CACE.cace_fe_hasta                 >  SYSDATE
                  AND (CACE.cace_fe_desde                <  SYSDATE
                    or CACE.cace_fe_ultimo_cambio        <  SYSDATE) --condição para retornar as renovações ainda não vigentes
                  AND capu.capu_carp_cd_ramo     = ENDO.cacw_carp_cd_ramo
                  AND capu.capu_cd_producto      = ENDO.cacw_capu_cd_producto)
    LOOP
    --
      IF C1.AGRUPAMENTO = 'EP' AND C1.CERTIFICADO = 0 THEN
        NULL;
      ELSE
        --
        sVaLinha :=  C1.NOME_SEGURADO                           ||';'||
                     C1.CPF_CNPJ                                ||';'||
                     TO_CHAR(C1.DT_NASCIMENTO,'DD-MM-YYYY')     ||';'||
                     C1.RAMO                                    ||';'||
                     C1.APOLICE                                 ||';'||
                     C1.CERTIFICADO                             ||';'||
                     C1.PRODUTO                                 ||';'||
                     TO_CHAR(C1.INICIO_VIGENCIA,'DD-MM-YYYY')   ||';'||
                     C1.DS_COBERTURA                            ||';'||
                     C1.VALOR_COBERTURA                         ||';'||
                     C1.CONJUGE                                 ||';'||
                     C1.NRO_ENDOSSO                             ||';'||
                     C1.TP_TRANSACAO                            ||';'||
                     C1.DESCR_TRANS                             ||';'||
                     TO_CHAR(C1.PRIMEIRA_VIGENCIA,'DD-MM-YYYY') ||';'||
                     C1.PREMIO;
        --
        v_cmd  := 50;
        --
        UTL_FILE.PUT_LINE(fInFile1, sVaLinha);
        --
        V_CONT_TOTAL_PROCESSADO := V_CONT_TOTAL_PROCESSADO + 1;
      --
      END IF;
    --
    END LOOP; -- C1
  --
  END LOOP; -- C_VIG
  --
  v_cmd  := 100;
  --
  PKG_CONTROLES.P_GRAVA_CONTADOR(P_ORD
                                ,P_SUB_ORD
                                ,P_LETRA_ORD
                                ,P_DATA
                                ,PKG_CONTROLES.v_total_processado
                                ,V_CONT_TOTAL_PROCESSADO);
  --
  v_cmd  := 150;
  --
  UTL_FILE.FCLOSE(fInFile1);
  --
EXCEPTION
  WHEN OTHERS THEN
  --
  GRAVAR_ERRO(P_ORD
             ,' - P_RESSEGURO_SEMANAL'
             ,'ERRO'
             ,v_cmd
             ,'Reg.: '
             ,SQLERRM);
  --
  UTL_FILE.FCLOSE(fInFile1);
  --
  raise_application_error (-20500,'Erro '||P_ORD||' - P_RESSEGURO_SEMANAL - Acesso: '||v_cmd||' - '||SQLERRM);

  --
END;
/
