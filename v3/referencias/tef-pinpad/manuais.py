"""Baixa ou verifica as edições catalogadas, sem substituir arquivos locais."""
import argparse
import csv
import hashlib
from pathlib import Path
import subprocess
import tempfile

BASE = Path(__file__).resolve().parent
DESTINO = BASE / "originais"


def conferir(arquivo, esperado):
    if hashlib.sha256(arquivo.read_bytes()).hexdigest() != esperado:
        raise ValueError("SHA-256 divergente. Confira a edição antes de atualizar o índice.")


def obter(nome, sha256, url, verificar):
    if not nome or Path(nome).name != nome or not url.startswith("https://"):
        raise ValueError("Entrada inválida no catálogo")
    destino = DESTINO / nome
    if verificar or destino.exists():
        conferir(destino, sha256)
        return
    DESTINO.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=DESTINO) as pasta:
        arquivo = Path(pasta) / nome
        subprocess.run(["curl", "--proto", "=https", "-fsSL", "--max-time", "60",
                        "--output", str(arquivo), url], check=True)
        conferir(arquivo, sha256)
        # Publica o arquivo completo apenas se o destino ainda estiver livre.
        destino.hardlink_to(arquivo)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--verificar", action="store_true", help="Apenas confere as cópias locais")
    args = parser.parse_args()
    erros = 0
    with (BASE / "fontes.tsv").open(encoding="utf-8") as catalogo:
        for item in csv.DictReader(catalogo, delimiter="\t"):
            try:
                obter(item["arquivo"], item["sha256"], item["url"], args.verificar)
                print("OK", item["arquivo"])
            except (ValueError, OSError, subprocess.CalledProcessError) as erro:
                print("FALHA", item["arquivo"], erro)
                erros += 1
    return int(erros > 0)


if __name__ == "__main__":
    raise SystemExit(main())
