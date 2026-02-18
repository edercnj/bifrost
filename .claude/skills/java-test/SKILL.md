---
name: java-test
description: "Skill: Java Testing — Guia para implementar testes robustos usando JUnit 5, AssertJ e Testcontainers."
---

# Skill: Java Testing

## Princípios

1.  **Testes de Unidade (Domain):** Rápidos, sem I/O, mocks apenas para portas.
2.  **Testes de Integração (Adapters):** Testcontainers para DB, RabbitMQ, Redis. Sem H2 (use o DB real).
3.  **Testes de Componente (Component):** `@QuarkusTest` levantando o contexto CDI.

## Bibliotecas

- **JUnit 5:** Runner padrão.
- **AssertJ:** Asserções fluentes (`assertThat(result).isEqualTo(expected)`).
- **Mockito:** Para unit tests de domain services.
- **Testcontainers:** Para dependências externas.
- **REST Assured:** Para testes de API.

## Checklist de Qualidade de Teste

- [ ] Nome descritivo: `deveRejeitarTransacaoQuandoSaldoInsuficiente()`
- [ ] Padrão AAA (Arrange, Act, Assert).
- [ ] Sem lógica condicional (if/loop) no teste.
- [ ] Asserção única (ou soft assertions) por conceito.
- [ ] Independente de ordem de execução.

## Exemplo: Testcontainers (PostgreSQL)

```java
@QuarkusTest
@TestProfile(IntegrationTestProfile.class)
class MerchantRepositoryTest {

    @Inject
    MerchantRepository repository;

    @Test
    void shouldFindMerchantById() {
        // Arrange
        var merchant = new MerchantEntity("M001", "Padarosa");
        repository.persist(merchant);

        // Act
        var result = repository.findById("M001");

        // Assert
        assertThat(result).isNotNull();
        assertThat(result.getName()).isEqualTo("Padarosa");
    }
}
```
