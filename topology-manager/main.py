
from fastapi import FastAPI
from pathlib import Path
import re

app = FastAPI(
    title="Topology Manager API",
    description="Kathara topology analysis",
    version="2.0.0"
)

TOPOLOGY_DIR = Path("/mnt/c/Users/user/Desktop/linux 1911")


def parse_topology():
    lab_file = TOPOLOGY_DIR / "lab.conf"

    if not lab_file.exists():
        return {"error": "lab.conf not found"}

    nodes = {}
    networks = {}

    content = lab_file.read_text(encoding="utf-8")

    for line in content.splitlines():
        line = line.strip()

        # Пропускаем пустые строки и комментарии
        if not line or line.startswith("#"):
            continue

        match = re.match(
            r'^([A-Za-z0-9_-]+)\[([^\]]+)\]\s*=\s*(.*?)\s*$',
            line
        )

        if not match:
            continue

        node_name, key, value = match.groups()

        # Убираем кавычки вокруг значений
        value = value.strip().strip('"').strip("'")

        if node_name not in nodes:
            nodes[node_name] = {
                "name": node_name,
                "interfaces": [],
                "settings": {}
            }

        # Цифровой ключ означает подключение к сетевому сегменту
        if key.isdigit():
            interface = {
                "interface": int(key),
                "network": value
            }

            nodes[node_name]["interfaces"].append(interface)

            if value not in networks:
                networks[value] = []

            networks[value].append({
                "node": node_name,
                "interface": int(key)
            })

        else:
            settings = nodes[node_name]["settings"]

            # Сохраняем повторяющиеся параметры, например port
            if key in settings:
                if not isinstance(settings[key], list):
                    settings[key] = [settings[key]]

                settings[key].append(value)
            else:
                settings[key] = value

    return {
        "node_count": len(nodes),
        "network_count": len(networks),
        "nodes": list(nodes.values()),
        "networks": networks
    }


@app.get("/")
def home():
    return {
        "message": "Topology Manager is running",
        "status": "online"
    }


@app.get("/topology")
def get_topology():
    return parse_topology()


@app.get("/devices")
def get_devices():
    data = parse_topology()

    if "error" in data:
        return data

    return {
        "node_count": data["node_count"],
        "devices": data["nodes"]
    }


@app.get("/networks")
def get_networks():
    data = parse_topology()

    if "error" in data:
        return data

    return {
        "network_count": data["network_count"],
        "networks": data["networks"]
    }
