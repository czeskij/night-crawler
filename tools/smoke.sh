#!/usr/bin/env bash
# Test dymny: uruchamia grę bez okna na kilkaset klatek (z walką każdą bronią)
# i kończy się błędem, jeśli którykolwiek skrypt się nie wczytał albo rzucił błąd.
# Użycie: tools/smoke.sh [ścieżka do Godota]
set -u
GODOT="${1:-godot}"
cd "$(dirname "$0")/.."

# rejestruje klasy z class_name (potrzebne po świeżym klonie albo dodaniu nowej klasy)
"$GODOT" --headless --path . --import >/dev/null 2>&1

status=0
for weapon in 1 2 3; do
	log="$("$GODOT" --headless --path . --quit-after 300 -- \
		--weapon="$weapon" --enemy-near=2 --combo=30,45,60,s80,120,160 2>&1)"
	if grep -E "SCRIPT ERROR|Parse Error|Failed to load script" -A2 <<<"$log"; then
		echo "BŁĄD: skrypty zgłosiły błędy (broń $weapon)"
		status=1
	elif ! grep -q "Miasto:" <<<"$log"; then
		echo "BŁĄD: gra nie wystartowała (broń $weapon)"
		tail -20 <<<"$log"
		status=1
	else
		echo "OK: broń $weapon"
	fi
done
exit $status
