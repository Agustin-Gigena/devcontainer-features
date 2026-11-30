# Pendiente: soporte Zed en git-extended (continuar tras reinicio)

Usar la skill `brainstorming` (instalada por el usuario) para pensar el diseño con el usuario.

## Tarea
`gcr` y `gwr` (src/git-extended) deben funcionar también en el IDE Zed.

## Estado actual
- `gwr`: detecta `TERM_PROGRAM=vscode` → corre `code --add <worktree>` (guard `command -v code` desde el fix 1.7.0).
- `gcr`: no toca el IDE hoy (VS Code tampoco).
- Versión publicada: 1.10.0 (CI verde). `dotnet-tools:1.1.0` publicada.

## Datos ya verificados (NO volver a buscar)
1. Terminal integrado de Zed setea `ZED_TERM=true` y `TERM_PROGRAM=zed`
   (source: zed-industries/zed `crates/terminal/src/terminal.rs` L649-657).
2. Zed CLI (zed.dev/docs/reference/cli):
   - `zed -a <path>` agrega al proyecto/ventana activa (equiv. a `code --add`).
   - `zed -n <path>` ventana nueva. Sin flags: sidebar de la ventana actual.
   - CLI incluido en Linux (`zed` o `zeditor`).
3. Patrón de test para IDEs: binario fake en PATH que loguea `ZED-RAN` +
   `TERM_PROGRAM=zed` exportada (mismo patrón del test de VS Code en test.sh).

## Preguntas para el brainstorm
- ¿`zed -a` (agregar a ventana actual) o `zed -n` (ventana nueva)?
- ¿Qué significa "gcr en Zed"? (gcr no hace nada específico de IDE hoy).
- ¿Nueva opción en devcontainer-feature.json o detección automática?
- Edge: Zed SSH remote (el CLI `zed` puede no existir en el server) — guard grácil.

Borrar este archivo cuando la tarea esté terminada.
