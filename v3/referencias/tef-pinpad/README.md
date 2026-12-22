# TEF e pinpad • acervo de 22/12/2026

Para estudar a venda presencial, comece pelo [fluxo do pinpad](../../fase-3-control-plane/pinpad-abecs.md) e pela [SPEC-032](../../fase-3-control-plane/SPEC-032-vanir-cargas-emv-bin-mcc.md). O protocolo do pinpad cobre a conversa local com o dispositivo. O dialeto do autorizador cobre a conversa do Huginn com cada parceiro.

## Obter os 12 documentos oficiais junto ao fonte

Na raiz do clone, com Python 3.10+ e curl, execute o primeiro comando para obter os arquivos e o segundo para conferir a pasta sem rede.

```sh
python3 v3/referencias/tef-pinpad/manuais.py
python3 v3/referencias/tef-pinpad/manuais.py --verificar
```

O [catálogo](fontes.tsv) fixa URL e SHA-256 por arquivo. A pasta local `originais/` fica fora do Git para respeitar as condições de distribuição dos editores. O comando preserva arquivos existentes e termina com erro se uma edição mudar. Confira a revisão no portal e as mudanças de contrato antes de atualizar o catálogo. O hash identifica a cópia consultada. A vigência para homologação depende do acordo com a adquirente.

| Fonte oficial | Edição ou atualização | Uso |
|---|---|---|
| [ABECS • Pinpad v2.20](https://abecs.org.br/certificacao-funcional-de-pinpad) | Manual de 28/02/2025, SU001 e SU002 de 17/12/2025 | Carga e versionamento (§3.5 e cap. 4), seleção (§3.7), contato e aproximação (§6.9). Ler os três PDFs em conjunto. |
| [Cielo Conecta • fluxo](https://docs.cielo.com.br/conecta/docs/fluxos) e [tabelas](https://docs.cielo.com.br/conecta/docs/comandos-para-manutencao-de-tabelas-emv) | 14/08/2026 | [Consulta de versão](https://docs.cielo.com.br/conecta/docs/ppc_cmd_tab_ver) e [carga de AIDs e CAPKs](https://docs.cielo.com.br/conecta/docs/ppc_cmd_tab_load) pela biblioteca. |
| [Stone • TEF](https://tefdoc.stone.com.br/docs/getting-started) e [integração desktop](https://tefdoc.stone.com.br/docs/client-tef-com-a-automa%C3%A7%C3%A3o-comercial) | 02/02/2025 | A [atualização de tabelas](https://tefdoc.stone.com.br/reference/for%C3%A7ar-atualiza%C3%A7%C3%A3o-de-tabelas) foi atualizada em 31/01/2025. |
| [PagBank • TEF](https://developer.pagbank.com.br/docs/tef) e [software houses](https://developer.pagbank.com.br/v1/docs/tef-requisitos) | 26/08/2026 | Habilitação e participantes do fluxo. |

As datas das nove páginas em Markdown vêm de `updatedAt` em UTC. São datas de edição da página. Os exemplos de uma biblioteca não definem o protocolo de todas as adquirentes.

## Protocolos de host para comparação histórica

O repositório já contém o [mapa de bits Cielo 4.1-09d](../dialeto-cielo/cielo-mapa-bits.md) e a [matriz de mensagens](../dialeto-cielo/cielo-matriz-mensagens.md). As três cópias externas a seguir foram publicadas por terceiros e podem exigir cadastro. Estão aqui apenas como referências de pesquisa. Para habilitar uma rota, registrar a edição fornecida pelo parceiro, seu perfil de aceitação e o resultado da homologação.

| Documento | Data verificável | Onde procurar |
|---|---|---|
| [Rede • PDV Dedicado L.06.03.01](https://pdfcoffee.com/pdvdedicado-l060301-1pdf-pdf-free.html) | Agosto de 2017 na capa | AID Table e CA Public Keys |
| [PagSeguro • ISO 8583 TEF 1.2.1](https://pt.scribd.com/document/435832279/Especificacao-ISO-8583-PagSeguro) | 12/02/2019 para 1.2.1. Última linha de 28/02/2019 grafada 1.21 | Aplicações p. 44, chaves p. 47, carga p. 54 |
| [Adiq • Soluções de captura](https://pt.scribd.com/document/1067266795/Especificacao-de-Integracao-Para-Solucoes-de-Captura-Dos-Parceiros-ADIQ-1-12-1) | Data sem confirmação. Capa 01.12 e rodapé 1.12.1 | Aplicações 008 e chaves públicas 013 |
