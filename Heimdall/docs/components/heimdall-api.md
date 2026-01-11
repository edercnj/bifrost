---
id: heimdall-api
title: Heimdall API
type: Component-Architecture
version: 3.0.0
compatibility: ["heimdall-v3.0"]
tech_stack: ["Java 21", "Quarkus 3.x", "gRPC"]
domain: Discovery-API
owners: ["Bifrost Platform Team"]
status: Draft
---

# Heimdall API

## 1. Papel e Responsabilidade

O **Heimdall API** expõe as operações de gerenciamento e consulta de topologia.

### 1.1 Responsabilidades

| Responsabilidade           | Descrição                     |
| :------------------------- | :---------------------------- |
| **Map Management**         | Gerencia mapas de topologia   |
| **Seed Server Config**     | Configura Seed Servers        |
| **Signing Key Management** | Gerencia chaves de assinatura |
| **Admin Operations**       | Operações administrativas     |

---

## 2. Interfaces

### 2.1 gRPC Services

```protobuf
service TopologyService {
  rpc GetMap(GetMapRequest) returns (TopologyMap);
  rpc RebuildMaps(RebuildRequest) returns (RebuildResponse);
  rpc InvalidateCache(InvalidateRequest) returns (Empty);
}

service SeedServerService {
  rpc ListSeedServers(Empty) returns (SeedServerList);
  rpc UpdateSeedServer(SeedServer) returns (SeedServer);
}
```

---

## 3. Endpoints

| Endpoint              | Método | Descrição              |
| :-------------------- | :----- | :--------------------- |
| `/admin/maps/rebuild` | POST   | Força rebuild de mapas |
| `/admin/cache/purge`  | POST   | Purga cache CDN        |
| `/health`             | GET    | Health check           |

---

## 4. Referências

- [Heimdall.md](../Heimdall.md)
