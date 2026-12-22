# Verificação de 15/12/2026

## Edição local

Chrome 157 em modo automatizado, carregando arquivos locais, com conexões HTTPS de página bloqueadas durante a verificação. Foram percorridos 67 HTMLs a 1440 × 1040 e 390 × 844. Carregaram os 65 diagramas SVG da edição por páginas. A versão contínua reutiliza as figuras do corpo do livro. A varredura de 5.340 ocorrências de links no conjunto de páginas não encontrou arquivo local ausente nem âncora interna inexistente. Não houve estouro horizontal da página ou exceções JavaScript observadas. Tabelas largas e código usam rolagem própria. Não houve verificação integral de destinos externos.

Inspeção visual amostral da abertura, fluxo de confirmação, catálogo em celular e sumário contínuo. Exercícios interativos com os cinco cenários de rota, busca móvel de F050, mudança do limite da reserva, inspeção do campo de valor ISO e filtro E2E-030. Não constitui auditoria de acessibilidade ou homologação do gateway.

## Coerência do plano

Validada a leitura do JSON, unicidade de IDs, precedência das dependências das 23 specs e das 18 operações, correspondência dos vínculos nos dois sentidos entre operações, jornadas e fluxos, destinos de requisitos funcionais e de qualidade e existência dos arquivos citados no Markdown. As 22 specs de origem diferentes da SPEC-043 estão ligadas a pelo menos uma operação. A SPEC-043 está fora do plano.

O inventário automatizado inclui 479 arquivos, entre eles os oito manuais fornecidos. Há 789 ocorrências de cabeçalhos de cenário, com duplicação histórica. Esse índice não substitui revisão humana de cada regra. As escolhas de infraestrutura, formatos de API candidatos, números de exemplo e critérios de piloto ainda precisam de validação no refinamento.

## Biblioteca e sistemas

Compilação isolada de 144 fontes da b8583 em `2652ee8019229eb9cc47c945253cd384cce5b885` com JDK 21 e SLF4J API 2.0.20. Três vetores de ida e volta preservaram o conteúdo. O quarto expôs assimetria no perfil BASE_2021. Código de saída do ensaio igual a 1. [Resultado](resultado.txt) e [procedimento](../biblioteca.html). Nenhum código dos repositórios foi modificado. Não foram executados o gateway, as integrações com adquirentes, os cenários de produção ou o fluxo do Forge.

## Verificação posterior da integração

A evidência acima é a fotografia anterior às correções. Na [biblioteca a5eecb4](https://github.com/bifrost-project/b8583/commit/a5eecb47059794daa679a829a303053ce42f9336), o Maven Wrapper concluiu `clean verify` com 1.669 testes, sem falhas, erros ou testes ignorados. A cobertura JaCoCo foi de 98,18% em linhas e 95,80% em ramos. O comparador de API não encontrou versão anterior publicada para a comparação.

No [simulador f500123](https://github.com/bifrost-project/authorizer-simulator/commit/f500123bd94dc1fc81a3b1821750f02aeb820102), `mvn clean verify` executou 899 testes, sem falhas, erros ou testes ignorados. A dependência empacotada e o JAR testado da biblioteca tinham o mesmo SHA-256, `1b943cc7ab8a11648864ff3f517b36bc2a7881d773a278ec5c0590ad6deb941c`. Nenhum pacote foi publicado no registro com esse ensaio.

## Revisão do pinpad e das tabelas por adquirente em 22/12/2026

Sobre a base do guia `aa13bf3`, o [capítulo de EMV](../emv.html#pinpad) incorpora o [anexo de pinpad](../../fase-3-control-plane/pinpad-abecs.md). O [acervo de TEF](../../referencias/tef-pinpad/README.md) tem inventário próprio. A consulta histórica preserva o modelo inicial da SPEC-032 e aponta para o contrato atualizado.

- O Chrome abriu 67 páginas a 1440 × 1040 e 390 × 844. Sem exceções de JavaScript, imagens locais quebradas ou estouro horizontal da página. A busca por `PP_AIDTABINFO`, o sumário e o link da abertura chegaram ao anexo. A inspeção estática validou 5.428 destinos locais incluindo imagens, scripts e folhas de estilo.
- Conferidos os vínculos das 23 especificações e 18 operações e as referências entre operações, 17 jornadas e 97 fluxos. O ensaio local de download comparou as 12 edições oficiais por SHA-256. A verificação falhou como esperado com arquivo ausente e com conteúdo alterado, preservando o arquivo divergente.
- O PostgreSQL 16.16 criou as oito tabelas do DDL. A [prova SQL](pinpad.sql) insere AIDs, CAPKs e certificados de duas redes, altera uma delas, verifica a outra e rejeita índice repetido, rede de origem 00 e versão global de AID.

Para repetir o último ensaio, use um banco PostgreSQL 16 de teste vazio. A partir da raiz do clone, com `PGDATABASE` apontando para esse banco, execute o DDL e os dados fictícios na mesma sessão. O comando abaixo descarta também o esquema ao final.

```sh
{
  echo 'BEGIN;'
  sed -n '/^CREATE TABLE emv_tags/,/^-- Carga inicial:/p' v3/fase-3-control-plane/SPEC-032-*.md
  sed '/^BEGIN;$/d' v3/guia/provas/pinpad.sql
} | psql -X -v ON_ERROR_STOP=1
```

Os ensaios validam o modelo de dados e a documentação. A implementação do fluxo, a execução em pinpad físico e a homologação por adquirente permanecem no plano.
