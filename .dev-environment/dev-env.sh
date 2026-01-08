#!/usr/bin/env bash
set -euo pipefail

NETWORK_NAME="bifrost-dev-net"
K3D_CLUSTER_NAME="bifrost-stamp-dev"

LOCALSTACK_CONTAINER="bifrost-localstack"
LOCALSTACK_IMAGE="localstack/localstack:latest"
LOCALSTACK_SERVICES="s3,dynamodb,sqs,sns,lambda,apigateway,sts,iam,cloudformation"
LOCALSTACK_PORT="4566"

YUGABYTE_CONTAINER="bifrost-yugabyte"
YUGABYTE_IMAGE="yugabytedb/yugabyte:latest"

RABBIT_CONTAINER="bifrost-rabbitmq"
RABBIT_IMAGE="rabbitmq:3-management"

DRAGONFLY_CONTAINER="bifrost-dragonfly"
DRAGONFLY_IMAGE="docker.dragonflydb.io/dragonflydb/dragonfly"

MINIO_CONTAINER="bifrost-minio"
MINIO_IMAGE="quay.io/minio/minio"

create_network() {
  if ! docker network inspect "$NETWORK_NAME" >/dev/null 2>&1; then
    docker network create "$NETWORK_NAME"
  fi
}

start_localstack() {
  docker run -d --name "$LOCALSTACK_CONTAINER" --network "$NETWORK_NAME" \
    -p "${LOCALSTACK_PORT}:4566" \
    -e SERVICES="$LOCALSTACK_SERVICES" \
    "$LOCALSTACK_IMAGE"
}

start_yugabyte() {
  docker run -d --name "$YUGABYTE_CONTAINER" --network "$NETWORK_NAME" \
    -p 5433:5433 "$YUGABYTE_IMAGE" \
    bin/yugabyted start --daemon=false
}

start_rabbitmq() {
  docker run -d --name "$RABBIT_CONTAINER" --network "$NETWORK_NAME" \
    -p 5672:5672 -p 15672:15672 "$RABBIT_IMAGE"
}

start_dragonfly() {
  docker run -d --name "$DRAGONFLY_CONTAINER" --network "$NETWORK_NAME" \
    -p 6379:6379 "$DRAGONFLY_IMAGE"
}

start_minio() {
  docker run -d --name "$MINIO_CONTAINER" --network "$NETWORK_NAME" \
    -p 9000:9000 -p 9001:9001 \
    -e MINIO_ROOT_USER=minioadmin \
    -e MINIO_ROOT_PASSWORD=minioadmin \
    "$MINIO_IMAGE" server /data --console-address ":9001"
}

start_k3d_cluster() {
  k3d cluster create "$K3D_CLUSTER_NAME" \
    --api-port 6550 \
    -p "80:80@loadbalancer" \
    -p "443:443@loadbalancer" \
    --k3s-arg "--disable=traefik@server:0" \
    --network "$NETWORK_NAME"
}

start_all() {
  create_network
  start_localstack
  start_yugabyte
  start_rabbitmq
  start_dragonfly
  start_minio
  start_k3d_cluster
}

stop_all() {
  docker stop "$LOCALSTACK_CONTAINER" "$YUGABYTE_CONTAINER" "$RABBIT_CONTAINER" "$DRAGONFLY_CONTAINER" "$MINIO_CONTAINER" || true
  k3d cluster stop "$K3D_CLUSTER_NAME" || true
}

destroy_all() {
  docker rm -f "$LOCALSTACK_CONTAINER" "$YUGABYTE_CONTAINER" "$RABBIT_CONTAINER" "$DRAGONFLY_CONTAINER" "$MINIO_CONTAINER" || true
  k3d cluster delete "$K3D_CLUSTER_NAME" || true
  docker network rm "$NETWORK_NAME" || true
}

case "${1:-}" in
  up) start_all ;;
  stop) stop_all ;;
  destroy) destroy_all ;;
  *) echo "Usage: $0 [up|stop|destroy]" ;;
esac
