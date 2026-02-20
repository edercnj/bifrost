---
id: svalinn-security-checklist
title: Svalinn Security Checklist
version: 1.0.0
generated_at: 2026-01-11
status: Active
---

# ✅ Svalinn Security Checklist

## PKI Security

- [x] Root CA offline (air-gapped)
- [x] Intermediate CA in HSM/Vault
- [x] Shamir (3/5) for unseal
- [x] Key rotation scheduled

## Operations

- [x] RBAC for all operations
- [x] WORM audit logging
- [x] Multi-party approval
- [x] CRL freshness monitoring

## Infrastructure

- [x] mTLS on all connections
- [x] Network isolation
- [x] Pod Security Standards
