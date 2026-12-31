# Parchis Star Cheat — Gh0st77

`.dylib` para **Parchis Star (iOS)**. Todo se resuelve en **runtime** (il2cpp + ObjC), sin offsets.
Incluye menú flotante con **SIEMPRE 6** y botón **RESET**.

## Archivos
- `Cheat.mm` — código del cheat (ObjC++).
- `substrate.h` — declaración mínima de `MSHookFunction`.
- `.github/workflows/build.yml` — compila `ParchisCheat.dylib` en GitHub Actions.

## Compilar desde GitHub (navegador)
1. Sube esta carpeta a un repo de GitHub (Add file → Upload files desde el navegador).
2. Ve a **Actions → Build ParchisCheat.dylib → Run workflow**.
3. Cuando acabe, descarga el artifact **ParchisCheat-dylib** (contiene `ParchisCheat.dylib`).
   - También puedes crear un tag (ej. `v1.0`) y saldrá en **Releases**.

## Instalar en el iPhone
1. Copia `ParchisCheat.dylib` a `/Library/MobileSubstrate/DynamicLibraries/`.
2. Crea `ParchisCheat.plist` al lado (esto lo carga automáticamente en el juego):
```xml
{ Filter = { Bundles = ( "com.parchisstar.match3games" ); }; }
```
   Cambia el bundle id por el real del juego (verifícalo con `plutil` / Filza si es distinto).
3. Respring y abre el juego. Aparece el panel flotante.

> Requiere que el dispositivo tenga los símbolos de substrate (unc0ver / Taurine / Dopamine).
> Con Dopamine (ellekit) `MSHookFunction` existe igualmente.

## Uso
- **SIEMPRE 6: ON/OFF** — al activar, todos los dados (y cualquier RNG de 1..N detectado)
  devuelven el valor máximo (6). Funciona online porque el valor se altera **antes** de
  enviarse al servidor: el dado de tu turno llega como 6.
- **RESET (todo normal)** — desactiva todo y deja los dados normales.

## Cómo funciona (runtime, sin offsets)
- Resuelve `il2cpp_*` con `dlsym(RTLD_MAIN, ...)`.
- Recorre todas las assemblies (`il2cpp_domain_get_assemblies`).
- Engancha con `MSHookFunction`:
  - `UnityEngine.Random.Range(int, int)`
  - `System.Random.Next()`, `Next(int)`, `Next(int, int)`
  - Métodos 0-args que devuelven `Int32` y contienen `roll/dice/dado` en clases típicas (`Dice*`, `GameManager`, `BoardManager`, `TurnManager`, ...)
- Además barre clases ObjC y swizzlea selectores 0-args con `roll/dice/random/dado` que devuelvan entero.
- Si el juego usa **RNG nativo C** (`arc4random`/`rand`), se añade como hook extra más abajo si hace falta.

## Notas
- Si el juego deja de dar 6, abre el panel y mira `il2cpp:N objc:M`: si `il2cpp:0`, el binario
  no usa il2cpp (entonces el fallback ObjC se encarga). Con eso se puede ajustar sin buscar offsets.
