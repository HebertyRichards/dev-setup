-- Tentativas de login e envios de formulário (sem Redis na hospedagem compartilhada). Chave em SHA-256.
CREATE TABLE rate_limits (
    limit_key CHAR(64) NOT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_rate_limits_key_time (limit_key, created_at),
    INDEX idx_rate_limits_time (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=ascii;
