#!/bin/bash
echo "CNSA 2.0 NAC - CLIENT-SIDE EVIDENCE"
echo "------------------------------------------------------------"

echo "[1] Supplicant EAP status"
wpa_cli -p /run/wpa_supplicant -i eth0 status
echo "------------------------------------------------------------"

echo "[2] Trusted CA certificate (server validation)"
openssl x509 -in /shared/radius-cnsa2-ca.crt -noout -subject -issuer -dates
openssl x509 -in /shared/radius-cnsa2-ca.crt -noout -text | grep -E "Signature Algorithm|Public Key Algorithm" | head -3
echo "------------------------------------------------------------"

echo "[3] TLS handshake in supplicant log"
grep -E "Using TLS version|TLSv1.3|SSL_connect" /tmp/wpa-cnsa2.log | tail -6
echo "------------------------------------------------------------"

echo "[4] Network access after authorization"
ip -4 addr show eth0 | grep inet
GW=$(ip route | awk '/default/{print $3}')
echo "default gateway: $GW"
ping -c 2 -W 1 "$GW" | tail -2
echo "------------------------------------------------------------"
