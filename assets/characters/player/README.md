# Postać gracza z Mixamo

Wrzuć tu pliki postaci, a gra użyje ich zamiast proceduralnej sylwetki. Jeśli nie ma
pliku `model.*`, gracz zostaje przy postaci z `scripts/figure.gd`.

Każdy plik może mieć rozszerzenie `.fbx`, `.glb` albo `.gltf`. Nazwy plików muszą być
dokładnie takie jak w tabeli. Brakujące animacje są pomijane, więc możesz zacząć od
modelu i chodu.

| Plik | Co to jest | Przykład w Mixamo |
|---|---|---|
| `model` | postać ze skórą (**With Skin**) | dowolna postać albo własny model po auto-rigu |
| `idle` | stanie, pętla | *Breathing Idle* |
| `walk` | chód, pętla | *Walking* |
| `run` | bieg, pętla | *Running* |
| `slash1`, `slash2`, `slash3` | trzy cięcia combo | *Sword And Shield Slash*, *Great Sword Slash* |
| `spin` | Wir (obrót z mieczem) | *Sword And Shield Attack* (obrotowy) |
| `shoot` | strzał z pistoletu | *Pistol Shoot* |
| `hit` | reakcja na trafienie | *Hit Reaction* |
| `death` | śmierć, ostatnia klatka zostaje | *Dying* |
| `umbrella_hold` | poza prawej ręki uniesionej z parasolem | dowolna poza z ręką przy barku |

## Pobieranie z Mixamo

1. Wybierz albo wgraj postać i pobierz ją jako **FBX Binary, With Skin** i zapisz jako `model.fbx`.
2. Każdą animację pobierz z tą samą postacią jako **FBX Binary, Without Skin**, 30 fps.
3. Zaznaczenie **In Place** jest opcjonalne: gra i tak wycina ruch bioder w poziomie. Jeśli
   chód i bieg pobierzesz *bez* In Place, gra odczyta z nich prędkość, z jaką animacja
   przesuwa postać, i dopasuje tempo kroków do prędkości gracza.
4. Otwórz projekt w edytorze Godota, żeby zaimportował pliki.

## Co robi gra

- Przepina ścieżki animacji na kości modelu po nazwie i ignoruje prefiks `mixamorig:`, więc
  animacje z różnych pobrań pasują do jednego modelu.
- Skaluje model do 1,8 m wzrostu i obraca go o 180°, bo Mixamo patrzy w +Z, a gra w −Z.
- Chód i bieg miesza według prędkości (BlendSpace1D). Ciosy i strzał to jednorazowe
  animacje (OneShot) rozciągnięte do czasu trwania ciosu z `sword_combat.gd`, bo to on
  wyznacza okno trafień i ślad ostrza.
- Broń wkłada do lewej dłoni (`BoneAttachment3D`). Czasza parasola wisi nad tułowiem,
  a kij biegnie do prawej dłoni.

Ustawienia do dostrojenia są na górze `scripts/mixamo_character.gd`:
`weapon_grip` (jak broń leży w dłoni), `UMBRELLA_OFFSET` (wysokość parasola) i
`TARGET_HEIGHT`. Moment strzału względem animacji ustawia `SKELETAL_SHOT_LEAD`
w `scripts/pistol_combat.gd`.

Uruchomienie z flagą `-- --procedural` wymusza proceduralną postać, nawet gdy model tu jest.
Licencja Mixamo pozwala używać animacji w grach, ale nie pozwala rozpowszechniać samych
plików. Zastanów się, czy wrzucać je do publicznego repozytorium.
