# HEI-000 / STORY-001: Publisher (Map Generator + Signer)

**Epic:** HEI-000 — Fundação Heimdall
**Status:** Draft
**Autor:** Eder
**Estimativa:** 13 SP

## Objetivo

Implementar o **heimdall-publisher**: serviço Java que:
1. Escuta eventos do Brokkr (CellUp, CellDown) via RabbitMQ
2. Escuta eventos do Vanir (MerchantCreated, MerchantPlaced) via RabbitMQ
3. Consolida estado de Cells + Placement Rules
4. Gera TopologyMap JSON (customizado por Merchant)
5. Assina com ECDSA P-256 (Vault Transit)
6. Publica em MinIO Global (`topology-bucket`)
7. Notifica CDN para purge (se configurado)

Stack: **Java 21 + Quarkus, RabbitMQ consumer, Vault Transit, MinIO S3 client, ECDSA**

## Contexto

Fluxo:
```
Brokkr: CellUp event
    ↓
Publisher consumes
    ↓
Updates in-memory cell registry
    ↓
Vanir: MerchantCreated event
    ↓
Computes placement (Merchant → Cell)
    ↓
Generates TopologyMap for Merchant
    ↓
Signs with Vault (ECDSA P-256)
    ↓
Uploads to MinIO: topology-bucket/merchants/{merchantId}/map-{epoch}.json
    ↓
Purges CDN (if configured)
    ↓
Publishes: MapPublishedEvent (to CDC)
```

## Especificação

### Map Data Structure

```json
{
  "version": "1.0.0",
  "catalogEpoch": 12345,
  "generatedAt": "2026-02-17T14:30:00Z",
  "cells": [
    {
      "cellId": "cell-br-sp-001",
      "region": "BR",
      "subregion": "SP",
      "endpoints": [
        {
          "type": "HTTP",
          "host": "cell-br-sp-001.bifrost.io",
          "port": 443,
          "priority": 1
        },
        {
          "type": "ISO8583",
          "host": "iso.cell-br-sp-001.bifrost.io",
          "port": 8583,
          "priority": 1
        }
      ],
      "healthStatus": "HEALTHY",
      "features": [
        "CREDIT_SALE",
        "DEBIT_SALE",
        "PIX",
        "VOUCHER"
      ],
      "loadPercentage": 62
    }
  ],
  "merchants": [
    {
      "merchantId": "mid-123456789012345",
      "homeCell": "cell-br-sp-001",
      "replicaCells": ["cell-br-rj-001"],
      "stickyStrategy": "PRIMARY"
    }
  ],
  "signature": "MEUCIQCx...base64-signature...",
  "keyId": "heimdall-key-br-2026-02-v1",
  "signedAt": "2026-02-17T14:30:00Z"
}
```

### Publisher Service

```java
@ApplicationScoped
public class TopologyMapPublisher {

    @Inject RabbitTemplate rabbitTemplate;
    @Inject CellRegistry cellRegistry;
    @Inject PlacementRegistry placementRegistry;
    @Inject VaultTransitSigner signer;
    @Inject MinIOClient minioClient;
    @Inject Tracer tracer;

    /**
     * Main entry point: triggered by RabbitMQ events or scheduled
     */
    @RabbitListener(queues = "brokkr.events")
    public void onBrokkrEvent(BrokkrEvent event) {
        switch (event) {
            case CellUpEvent e:
                cellRegistry.registerCell(e.cellId(), e.cellMetadata());
                republishMapsForRegion(e.region());
                break;

            case CellDownEvent e:
                cellRegistry.deregisterCell(e.cellId());
                republishMapsForRegion(e.region());
                break;
        }
    }

    @RabbitListener(queues = "vanir.events")
    public void onVanirEvent(VanirEvent event) {
        switch (event) {
            case MerchantCreatedEvent e:
                placementRegistry.recordPlacement(
                    e.merchantId(),
                    e.homeCell()
                );
                publishMapForMerchant(e.merchantId());
                break;

            case MerchantDeactivatedEvent e:
                placementRegistry.removePlacement(e.merchantId());
                // No need to republish (merchant can't transact anyway)
                break;
        }
    }

    @Scheduled(every = "30m")
    public void periodicRefresh() {
        // Republish all maps every 30 minutes (ensures staleness < 30min)
        for (String region : cellRegistry.getRegions()) {
            republishMapsForRegion(region);
        }
    }

    @Transactional
    public void republishMapsForRegion(String region) {
        var span = tracer.spanBuilder("map.republish")
            .setAttribute("region", region)
            .startSpan();

        try (Scope scope = span.makeCurrent()) {

            // 1. Get all cells in region
            var cells = cellRegistry.getCellsByRegion(region);

            // 2. Get all merchants in region
            var merchants = placementRegistry.getMerchantsInRegion(region);

            // 3. Build map for each merchant
            for (var merchant : merchants) {
                var map = buildTopologyMap(merchant, cells);
                var signedMap = signer.sign(map);
                publishToMinIO(region, merchant.merchantId(), signedMap);
            }

            // 4. Also publish region-wide map (for non-merchant clients)
            var regionMap = buildRegionMap(region, cells);
            var signedMap = signer.sign(regionMap);
            publishToMinIO(region, "region", signedMap);

            span.setStatus(StatusCode.OK);

        } finally {
            span.end();
        }
    }

    private TopologyMap buildTopologyMap(Merchant merchant, List<Cell> cells) {
        var homeCell = merchant.homeStamp();  // From Vanir
        var replicaCells = merchant.replicaStamps();

        var cellDTOs = cells.stream()
            .map(c -> new CellDTO(
                c.cellId(),
                c.region(),
                c.subregion(),
                c.endpoints(),
                c.healthStatus().name(),
                c.features(),
                c.loadPercentage()
            ))
            .collect(Collectors.toList());

        var merchantDTOs = List.of(new MerchantDTO(
            merchant.id(),
            homeCell,
            replicaCells,
            "PRIMARY"
        ));

        return new TopologyMap(
            "1.0.0",
            catalogEpoch(),
            Instant.now(),
            cellDTOs,
            merchantDTOs
        );
    }

    private void publishToMinIO(String region, String merchantId, SignedMap signedMap) {
        String key = "topology-maps/" + region + "/" + merchantId + "/map-" +
                     catalogEpoch() + ".json";

        minioClient.putObject(
            "topology-bucket",
            key,
            signedMap.toJson().getBytes(StandardCharsets.UTF_8)
        );

        LOG.info("Published topology map: {}", key);
    }

    private long catalogEpoch() {
        return System.currentTimeMillis() / 1000;  // Unix timestamp
    }
}
```

### ECDSA P-256 Signing (Vault Transit)

```java
@ApplicationScoped
public class VaultTransitSigner {

    @Inject VaultClient vaultClient;
    @Inject ObjectMapper mapper;

    public SignedMap sign(TopologyMap map) throws Exception {
        // 1. Serialize map
        String mapJson = mapper.writeValueAsString(map);

        // 2. Call Vault Transit API to sign
        var signRequest = new TransitSignRequest(
            "heimdall-key-br-2026-02-v1",
            Base64.getEncoder().encodeToString(mapJson.getBytes())
        );

        var signResponse = vaultClient.transit().sign("heimdall-key", signRequest);
        String signature = signResponse.getSignature();  // base64

        // 3. Build signed map
        return new SignedMap(
            mapJson,
            signature,
            "heimdall-key-br-2026-02-v1",
            Instant.now().toString()
        );
    }
}

public record TransitSignRequest(
    String keyVersion,
    String plaintext  // base64-encoded
) {}

public record SignedMap(
    String mapJson,
    String signature,  // base64
    String keyId,
    String signedAt
) {
    public String toJson() {
        var map = JSON.parseObject(mapJson);
        map.put("signature", signature);
        map.put("keyId", keyId);
        map.put("signedAt", signedAt);
        return map.toJSONString();
    }
}
```

### CDN Purge (if Cloudflare configured)

```java
@ApplicationScoped
public class CloudflareCDNPurger {

    @Inject CloudflareClient cloudflareClient;
    @ConfigProperty(name = "heimdall.cdn.enabled")
    boolean cdnEnabled;

    public void purgeMapCache(String region, String merchantId) {
        if (!cdnEnabled) {
            return;
        }

        try {
            String path = "/topology-maps/" + region + "/" + merchantId + "/*";
            cloudflareClient.purgeByPath(path);
            LOG.info("Purged CDN cache for path: {}", path);
        } catch (Exception e) {
            LOG.error("Failed to purge CDN", e);
            // Don't fail the whole republish if purge fails
        }
    }
}
```

## Critérios de Aceitação (Gherkin)

```gherkin
Feature: Topology Map Publisher

  Scenario: Republish map when cell goes down
    Given Cells: BR-SP-001, BR-SP-002
    When Brokkr sends CellDownEvent for BR-SP-001
    Then Publisher republishes maps for region BR
    And new maps show only BR-SP-002 as available
    And signature is valid (ECDSA P-256)
    And catalogEpoch is incremented

  Scenario: Publish merchant-specific map
    Given a Merchant in home cell BR-SP-001
    When Vanir sends MerchantCreatedEvent
    Then Publisher generates TopologyMap for this Merchant
    And map contains: merchantId, homeCell, replicaCells, cells metadata
    And map is signed with heimdall-key
    And map is stored in MinIO: topology-maps/BR/{merchantId}/map-{epoch}.json

  Scenario: Purge CDN when map updated
    Given Cloudflare CDN is configured
    When Publisher republishes map
    Then Publisher calls CDN purge API
    And purge path is "/topology-maps/BR/merchant-123/*"

  Scenario: Periodic refresh ensures freshness
    Given a map was last published 25 minutes ago
    When scheduled refresh runs every 30 minutes
    Then all maps are republished
    And freshness SLO is satisfied (< 5min)

  Scenario: Map signature is valid
    Given I download TopologyMap from MinIO
    When I validate signature with Vault public key
    Then signature validation succeeds
    And map integrity is verified
```

## Sub-tarefas

1. **[HEI-001-A]** Implement CellRegistry (in-memory + persistence)
2. **[HEI-001-B]** Implement PlacementRegistry
3. **[HEI-001-C]** Implement TopologyMapBuilder
4. **[HEI-001-D]** Implement VaultTransitSigner (ECDSA P-256)
5. **[HEI-001-E]** Implement MinIOClient wrapper
6. **[HEI-001-F]** Implement CDN purge (Cloudflare)
7. **[HEI-001-G]** Implement RabbitMQ listeners (Brokkr, Vanir events)
8. **[HEI-001-H]** Integration tests + load tests (10k maps/min)

---

**Autor:** Eder
**Status:** Draft
