# Kathará Lab: VLAN, NAC (802.1X), FreeRADIUS, SQL и Suricata

Лаборатория на Kathará с четырьмя VLAN, Open vSwitch, проводным NAC через
hostapd/FreeRADIUS, базой RADIUS в MariaDB, инлайн-IPS Suricata и шлюзом
OpenWrt с WireGuard.

## Топология

| Узел | VLAN / сеть | Адрес | Роль |
|------|-------------|-------|------|
| webserver | VLAN 10 | 10.31.10.2 | nginx |
| dns | VLAN 10 | 10.31.10.53 | Technitium DNS |
| usermachine | VLAN 20 | 10.31.20.2 | webtop |
| kali | VLAN 30 + 10 + 20 | 10.31.30.3 (eth0) | админ |
| switch | OVS | 10.31.50.1 | Open vSwitch + hostapd + NAC gate |
| suricata | inline D1/D2 | — | IPS + EveBox agent |
| evebox | E | 192.168.50.2 | веб-интерфейс событий |
| firewall | D2 + WAN | 10.31.10.1 / 20.1 / 30.1 / 40.1 | OpenWrt, NAT, WireGuard |
| radius | R | 10.31.50.2 | FreeRADIUS 3, CNSA 2.0 |
| nacclient | VLAN 40 | DHCP 10.31.40.100+ | 802.1X-клиент |

VLAN: 10 — серверы, 20 — пользователи, 30 — администрирование,
40 — NAC-клиенты. OVS-порт `nac-ovs` (VLAN 40) по умолчанию закрыт
OpenFlow-правилом `drop` и открывается только после успешной
аутентификации 802.1X.

## Требования

- Windows с Docker Desktop (Linux containers) и WSL2.
- Kathará 3.8+ (`kathara --version`).
- Образы: `kathara-post-quantum-crypto`, `kathara-dns`, `kathara/sdn-new`,
  `arsipro/kali-network`, `arsipro/webtop-chrome`, `arsipro/suricata_kathara`,
  `arsipro/evebox_kathara`, `arsipro/openwrt-kathara:wireguard`.
- Внешний стек MariaDB RADIUS (контейнер `kathara-radius-mariadb`, БД `radius`,
  порт `172.17.0.1:3306`). Запускается из `docker.radius-management`
  (`docker compose up -d`).

## Секреты (локально, в Git не попадают)

Все реальные значения лежат в `shared/secrets/` — каталог исключён из Git.
В репозитории хранятся только шаблоны с плейсхолдерами:
`shared/sql-module.conf`, `shared/hostapd-nac.conf`,
`shared/wpa_supplicant-cnsa2.conf`, `shared/wireguard-client.conf.example`.

Перед первым запуском создайте файлы:

```bash
mkdir -p shared/secrets

# Общий секрет RADIUS (FreeRADIUS + hostapd), 8-253 символа [A-Za-z0-9._-]
openssl rand -hex 24 > shared/secrets/radius.secret

# Пароль пользователя radius в MariaDB (должен совпадать с реальным паролем БД)
printf '%s\n' 'CHANGE_ME_DB_PASSWORD' > shared/secrets/sql.secret

# Пароль 802.1X-пользователя administrator12 (должен совпадать с radcheck в БД)
printf '%s\n' 'CHANGE_ME_8021X_PASSWORD' > shared/secrets/radius-user.secret

# Приватный ключ WireGuard (по образцу shared/wireguard-client.conf.example)
cp shared/wireguard-client.conf.example shared/secrets/wireguard-client.conf
# затем впишите реальные PrivateKey/PublicKey/Endpoint

chmod 600 shared/secrets/*
```

Как это используется:

- `radius.startup` читает `radius.secret` и `sql.secret`, подставляет их в
  `clients.conf` и `mods-available/sql` внутри контейнера.
- `switch.startup` читает `radius.secret` и генерирует `/run/hostapd-nac.conf`
  из шаблона (один и тот же секрет для auth/acct).
- `nacclient.startup` читает `radius-user.secret` и генерирует конфиг
  wpa_supplicant в `/run/`.
- Шлюз OpenWrt читает WireGuard-ключи из `/shared/secrets/wireguard-client.conf`.

Если меняете пароль 802.1X-пользователя, обновите его в БД:

```sql
UPDATE radcheck SET value = 'NEW_PASSWORD'
WHERE username = 'administrator12' AND attribute = 'Cleartext-Password';
```

## Запуск

```bash
# 1. Внешняя БД RADIUS
cd ../docker.radius-management && docker compose up -d

# 2. Лаборатория
cd "<путь к проекту>"
kathara lstart
```

Порты на хосте: LuCI — http://localhost:8080, webtop — http://localhost:3000,
EveBox — http://localhost:5636, Technitium DNS — http://localhost:5380.

## Проверка

```bash
# Контейнеры
kathara list
docker ps

# OVS, VLAN и NAC
kathara exec switch -- ovs-vsctl show
kathara exec switch -- ovs-ofctl -O OpenFlow13 dump-flows s1
kathara exec switch -- hostapd_cli -p /run/hostapd -i eth6 status

# RADIUS и SQL
kathara exec radius -- tail -n 40 /tmp/radius-cnsa2-debug.log
kathara exec radius -- freeradius -XC
kathara exec radius -- sh -c 'tr -d "\r\n" < /shared/secrets/sql.secret > /tmp/.p; mysql -h 172.17.0.1 -u radius -p"$(cat /tmp/.p)" -e "SELECT 1" radius; rm -f /tmp/.p'

# NAC-клиент: авторизация и DHCP
kathara exec nacclient -- wpa_cli -i eth0 status
kathara exec nacclient -- ip -4 addr show eth0
kathara exec switch -- cat /tmp/nac-gate.log

# Связность VLAN
kathara exec kali -- ping -c 2 10.31.10.2
kathara exec kali -- ping -c 2 10.31.20.2
kathara exec kali -- ping -c 2 10.31.30.101

# DNS / DHCP
kathara exec kali -- nslookup webserver.kathara.lab 10.31.10.53
kathara exec firewall -- cat /tmp/dhcp.leases

# Suricata / EveBox
kathara exec suricata -- tail -n 30 /var/log/suricata/suricata.log
kathara exec suricata -- tail -n 30 /var/log/evebox-agent.log

# Firewall и WireGuard
kathara exec firewall -- iptables -L -n -v
kathara exec firewall -- wg show

# TLS 1.3 / CNSA 2.0 в RADIUS
kathara exec radius -- grep -E "TLSv1.3|ML-KEM|mldsa" /tmp/radius-cnsa2-debug.log
```

## Остановка

```bash
kathara lclean
```

## Безопасность

- Реальные секреты, приватные ключи и пароли не хранятся в Git; история
  репозитория очищена от старых значений.
- Если репозиторий когда-либо был публичным, смените пароль пользователя
  `radius` в MariaDB: эта операция требует root-доступа к СУБД.
- Не заменяйте плейсхолдеры в отслеживаемых шаблонах на реальные значения —
  используйте только `shared/secrets/`.

## Результаты проверки (10.12.2026)

- Все 10 контейнеров запускаются, `shared/` монтируется во все узлы.
- NAC: EAP-TTLS/PAP через FreeRADIUS, сертификат ML-DSA-87, TLS 1.3
  (`TLS_AES_256_GCM_SHA384`), hostapd переводит порт в `Authorized`,
  OVS открывает поток `priority=220` для MAC клиента.
- VLAN 10/20/30/40: DHCP-аренда в VLAN 40, DNS `10.31.10.53`,
  межвлановый роутинг через OpenWrt (TTL 63), HTTP 200,
  `webserver.kathara.lab` резолвится.
- RADIUS/SQL: записи в `radacct` и `radpostauth`, `Access-Accept` для
  `administrator12`.
- Suricata: inline IPS, алерты по HTTP/DNS/DHCP, потерь ядра нет.
- Веб-интерфейсы: LuCI :8080, Technitium :5380, EveBox :5636, webtop :3000.
- NAT/MASQUERADE работает, выход в интернет с VLAN есть.
- WireGuard: интерфейс `wg0` поднят, но handshake не устанавливается —
  внешний endpoint `192.168.232.252:51820` недоступен из этой сети.
  Для проверки туннеля нужен доступный VPN-сервер UniFi.
- `sysntpd` отключён: procd-jail не поддерживается в контейнере Kathara
  (цикл `pivot_root`), время синхронизируется с хостом.
