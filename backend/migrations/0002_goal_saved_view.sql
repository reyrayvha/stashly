-- Saldo terkumpul per target, dihitung dari ledger (GOAL-010..012).
-- saved = Σ setoran − Σ penarikan − efek reversal (reversal setoran mengurangi, reversal penarikan menambah).
CREATE VIEW goal_saved AS
SELECT d.goal_id,
       COALESCE(SUM(CASE d.kind
           WHEN 'deposit'    THEN d.amount
           WHEN 'withdrawal' THEN -d.amount
           WHEN 'reversal'   THEN CASE r.kind
               WHEN 'deposit'    THEN -d.amount
               WHEN 'withdrawal' THEN  d.amount
           END
       END), 0)::bigint AS saved
FROM goal_deposits d
LEFT JOIN goal_deposits r ON r.id = d.reverses_id
GROUP BY d.goal_id;
