#!/usr/bin/env bash
set -euo pipefail

# Cores para output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo -e "${RED}⚠️  ATENÇÃO: Este script irá DESTRUIR todo o ambiente de desenvolvimento do Bifrost. ⚠️${NC}"
echo -e "${RED}Isso inclui:${NC}"
echo -e "  - Cluster Kubernetes (K3d)"
echo -e "  - Containers de Dados (YugabyteDB, MinIO, RabbitMQ, Dragonfly)"
echo -e "  - Container LocalStack"
echo -e "  - Rede Docker 'bifrost-dev-net'"
echo ""
read -p "Tem certeza que deseja continuar? (y/N) " -n 1 -r
echo ""

if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    echo -e "${YELLOW}Operação cancelada.${NC}"
    exit 1
fi

echo -e "${YELLOW}Iniciando destruição...${NC}"

# Diretório base do script
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"

# Chama o script principal com o comando destroy
if [ -f "$SCRIPT_DIR/dev-env.sh" ]; then
    "$SCRIPT_DIR/dev-env.sh" destroy
    echo -e "${GREEN}✅ Ambiente destruído com sucesso.${NC}"
else
    echo -e "${RED}❌ Erro: Script dev-env.sh não encontrado em $SCRIPT_DIR${NC}"
    exit 1
fi
