-- Executar após o DDL da SPEC-032 em um banco vazio de teste.
-- Os valores opacos abaixo são marcadores fictícios, sem uso em um dispositivo.
BEGIN;

INSERT INTO emv_aids (acquirer_id, tab_recidx, app_type, aid, profile_parameters,
    application_label, tac_default, tac_denial, tac_online, terminal_floor_limit,
    contactless_transaction_limit)
SELECT rede, idx, '01', 'A0000000031010', '{}', 'Teste', '0000000000',
       '0000000000', '0000000000', 0, limite
FROM (VALUES ('REDE_A','01',50000), ('REDE_B','07',30000)) AS redes(rede, idx, limite);

INSERT INTO emv_capks (acquirer_id, tab_recidx, rid, capk_index, modulus, exponent,
    sha1_checksum, expiration_date)
SELECT acquirer_id, '01', 'A000000003', '52', 'teste', '03', 'teste', DATE '2030-01-01'
FROM emv_aids;

INSERT INTO emv_revoked
SELECT acquirer_id, '01', rid, capk_index, '112233' FROM emv_capks;

INSERT INTO table_versions
SELECT 'aids', acquirer_id, 1, 'teste', now() FROM emv_aids;

UPDATE emv_aids SET contactless_transaction_limit = 45000 WHERE acquirer_id = 'REDE_A';
UPDATE table_versions SET version = 2 WHERE scope_id = 'REDE_A';
UPDATE emv_capks SET status = 'REVOKED' WHERE acquirer_id = 'REDE_A';

DO $$
BEGIN
    IF (SELECT count(*) FROM emv_revoked) <> 2 OR
       (SELECT count(*) FROM emv_aids a
          JOIN table_versions v ON v.scope_id = a.acquirer_id AND v.table_name = 'aids'
          JOIN emv_capks k USING (acquirer_id)
        WHERE (a.acquirer_id, contactless_transaction_limit, version, k.status) IN
              (('REDE_A',45000,2,'REVOKED'),('REDE_B',30000,1,'ACTIVE'))) <> 2 THEN
        RAISE EXCEPTION 'Perfil, chave ou versão vazou de uma rede para outra';
    END IF;
    BEGIN
        UPDATE emv_aids SET acquirer_id = '00' WHERE acquirer_id = 'REDE_A';
        RAISE EXCEPTION 'Rede 00 aceita na origem';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO emv_revoked VALUES ('REDE_A','01','A000000003','52','445566');
        RAISE EXCEPTION 'Índice repetido na mesma rede e tabela';
    EXCEPTION WHEN unique_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO table_versions VALUES ('aids','*',1,'teste',now());
        RAISE EXCEPTION 'Versão global de AID aceita';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
END $$;

ROLLBACK;
