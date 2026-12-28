# dwl-instalador

> ### VERSIÓN 1.0.47
> - **Void Linux** (xbps + runit), **Arch Linux** (pacman + systemd), **Fedora 44 o superior** y **Nobara** (dnf + systemd), **Debian/Ubuntu** (apt + systemd), **Gentoo** (Portage + OpenRC o systemd), **Devuan** (APT/dpkg + sysvinit, OpenRC o runit), **Artix** (pacman + OpenRC, runit, s6 o dinit), **Alpine** (apk + OpenRC) y **Slackware** (slackpkg/installpkg + scripts rc.d). Admite cualquier derivada Arch/Artix identificada, sin una lista cerrada (ver **Derivadas**).
> - **Probado** en Void, Arch, Fedora 44 (minimal) (y Nobara 44 KDE), Debian 13.7 y **Devuan (validación funcional en equipo real confirmada)**. **Gentoo, Artix, Alpine y Slackware siguen pendientes de validación funcional en VM limpias con cada init**; las pruebas con mocks no sustituyen esa validación. La detección de derivadas no equivale a validación funcional en cada distribución.
> - **Funtoo y los sistemas inmutables (ostree) no están soportados.** Las derivadas Arch/Artix no necesitan figurar en una lista; las derivadas de Alpine/Slackware y las demás familias todavía requieren reconocimiento explícito. La detección no garantiza la compatibilidad funcional de cada distribución.
> - **wlroots 0.20:** si los repositorios no lo traen, el instalador lo **compila desde fuente** (tarda varios minutos). En Gentoo se busca el slot `gui-libs/wlroots:0.20`; en Devuan también se compila desde fuente porque el paquete `libwlroots-0.20-dev` requiere `libsystemd-dev`, que no se instala. Antes de compilar dwl/dwlb se exige que `pkg-config` proporcione exactamente `wlroots-0.20` de la serie 0.20; no se acepta el nombre genérico ni otras series. Con **libinput 1.33 o posterior**, la compilación aplica el parche upstream `34faf7a8` para compatibilizar `LIBINPUT_SWITCH_CAMERA_LENS_COVER` sin desactivar `-Werror`.
> - **Sesión:** si ya tienes un gestor de sesión (SDDM, GDM, LightDM…), el instalador te pregunta si lo cambia por greetd + tuigreet o si lo conserva. En el segundo caso, elige **dwl** en el menú de sesiones.
> - Se recomiendan **20 GB libres** para evitar errores de almacenamiento.

<img width="1280" height="800" alt="image" src="https://github.com/user-attachments/assets/cb50ae0b-92ae-415a-9641-f71ed6322a65" />

*Barra superior: tags 1–9 a la izquierda (el activo resaltado) y, a la derecha, CPU, RAM, volumen y hora entre corchetes.*

---

## Qué instala

| Componente | Para qué sirve |
|---|---|
| **dwl** | El compositor (gestor de ventanas) Wayland. Versión fijada al commit `01db8ae`; si el checkout o la verificación del commit fallan, el instalador se detiene en lugar de compilar otra versión |
| **[dwlb](https://github.com/kolunmi/dwlb)** | La **barra** superior (tags, layout, estado) — autor: *kolunmi* |
| **foot** | Emulador de terminal, con fondo transparente (alfa 0.75) |
| **wmenu** | Lanzador de aplicaciones (el equivalente a dmenu) |
| **lf** | Gestor de archivos en la terminal |
| **swaybg** | Fondo de pantalla |
| **grim** | Capturas de pantalla |
| **greetd + tuigreet** | Pantalla de inicio de sesión (en **tty1**, o **tty7** en Gentoo OpenRC, Artix, Alpine y Slackware), si no conservas tu gestor actual |
| **pipewire + wireplumber** | Audio |
| **JetBrainsMono Nerd Font** (opcional) | Fuente de la barra y la terminal; si se omite, se usa otra fuente disponible o `monospace` |
| Firefox (opcional), mpv, zathura, imv, btop | Navegador, video, PDF, imágenes, monitor |

El instalador instala todo lo de la tabla, compila dwl y dwlb, aplica tu configuración y configura el inicio de sesión. Firefox y Nerd Fonts se pueden omitir con las opciones descritas abajo; por defecto se instala todo como antes.

Además deja listo:

- Los **repositorios** nonfree y multilib activados en **Void** (ver abajo).
- La **zona horaria** (`/etc/localtime`, `TIMEZONE` en Void, `/etc/timezone` en Gentoo OpenRC y Devuan, y `chronyd`/`chrony` para la hora). Puedes escribir el país con espacios (`Costa Rica`, `Estados Unidos`).
- El **teclado**, tanto en la consola como en dwl: `KEYMAP` con systemd, `keymap` con OpenRC y XKB en `/etc/default/keyboard` con `setupcon` en Devuan.
- Atajos de teclado con **Super** como tecla principal (en dwl por defecto es Alt).
- `~/Atajos.txt` con los atajos completos, en texto plano para leerla con `nano`.
- Un fondo de pantalla por defecto en `~/Pictures/wallpaper.jpg` (anime 4K). Si ya tienes un fondo propio, el instalador no lo toca.
- Desactiva otros gestores de sesión si los hay (**lightdm, gdm, sddm, xdm, lxdm**) **solo si eliges greetd**. Se **desactivan**, no se desinstalan.

**No instala drivers de GPU ni Steam.** Eso lo eliges tú aparte, en un comando (ver [Steam y drivers](#-steam-y-drivers-opcional)).

### Fedora y Nobara

- Fedora no empaqueta **JetBrainsMono Nerd Font**: por defecto el instalador la descarga de la [release oficial de Nerd Fonts](https://github.com/ryanoasis/nerd-fonts/releases) a `~/.local/share/fonts`. Con `--without-nerd-fonts` no se descarga y se usa JetBrains Mono normal o `monospace` si no hay otra fuente.
- El instalador también instala **`patch`** y **`perl-interpreter`**. Sin `patch` el parche IPC de dwl no se aplica y la barra no marca el tag activo.
- `lf` no siempre está en los repositorios de Fedora. Si falta, el instalador avisa; instálalo a mano (`sudo dnf install lf` o desde un COPR).
- **Envoltorio `dwl`:** en Fedora y Nobara el binario real queda como `/usr/local/bin/dwl-bin`, y `/usr/local/bin/dwl` ejecuta `dwl-session`. Con greetd, la sesión la lanza `dwl-session` directamente; el envoltorio sirve si lanzas `dwl` por nombre desde una consola. Para recompilar dwl en Fedora usa **`dwl-rebuild`** (ver [Personalizar](#personalizar-tu-escritorio)), no `make install`.

### Arch

- El instalador hace una **actualización completa** (`pacman -Syu`) antes de instalar los paquetes. No hace instalaciones parciales.
- No activa `[multilib]`. Para Steam, ver [Steam y drivers](#-steam-y-drivers-opcional).

### Debian

- Las dependencias salen de `apt`. Si la versión no trae wlroots 0.20, el instalador lo compila desde fuente.
- **Firefox:** por defecto se instala `firefox-esr`; si APT no lo ofrece (por ejemplo, Ubuntu), se instala como snap. Con `--without-firefox` no se instala ni se consulta snap, y un Firefox existente se conserva.
- **Audio:** se instala **`pipewire-bin`**, que trae el servidor de PipeWire. El paquete `pipewire` solo trae las librerías. Sin `pipewire-bin` la barra no muestra el volumen (aparece `VOL 0%`). Esto está corregido desde la 1.0.23.

### Devuan

- Usa **APT/dpkg** y detecta el init activo a partir de PID 1 y de marcas de runtime: **sysvinit** (el predeterminado de Devuan), **OpenRC** —incluido OpenRC arrancado desde sysvinit— y **runit**. No instala el daemon/init de systemd ni cambia el init activo; rechaza una sesión que use systemd, un PID 1 desconocido y transacciones que intenten instalarlo o cambiar de init.
- Las versiones recientes de greetd y PipeWire pueden pedir `sysusers`: se solicitan **`systemd-standalone-sysusers`** y **`systemd-standalone-tmpfiles`**, utilidades para sistemas sin systemd, cuando APT las ofrece. Antes de cada instalación se simula la transacción completa y se cancela si intentaría añadir daemons o componentes de systemd, su integración con PAM/NSS, u otro init. **`libsystemd0` puede aparecer como biblioteca de runtime** (por ejemplo, como dependencia de `libseat1`); no es el daemon ni el init de systemd. Las actualizaciones del init que ya está activo no se consideran un cambio de init.
- **sysvinit:** usa `update-rc.d` y `service`/`/etc/init.d`. **OpenRC:** usa `rc-update` y `rc-service`; si el paquete trae un script SysV de greetd, lo conserva como respaldo y genera el servicio OpenRC. **runit:** usa `/etc/sv`, las copias materializadas de `runit-services` y `sv`, sin `systemctl`.
- Fuera de una sesión gráfica, si faltan **definiciones runit** de `dbus`, `seatd` o `chrony`, se pueden crear servicios mínimos en primer plano. Con una sesión abierta se conservan las definiciones nativas y, si faltan, solo pueden quedar plantillas locales diferidas: **no se enlazan ni arrancan**; si no se puede programar la activación, se avisa. No se detienen ni reinician esos servicios ni el gestor de sesión actual.
- Con runit y sesión activa, greetd y los servicios base quedan **diferidos al siguiente arranque** mediante un wrapper SysV propio en `/etc/init.d`; runit-init lo ejecuta desde `rc2.d` antes de `runsvdir`. No se edita `/etc/runit/2`. Para impedir que la emulación SysV active por su cuenta esos servicios, se crean bloques `override-sysv.d/*.block` sin sobrescribir los existentes. El helper respeta `default.runsvdir` y el `/etc/service` seleccionado; si runit tiene `no.emulate.sysv`, está en el runlevel `solo`, no existe `/etc/runit/2` o `run_sysv_scripts` no permite verificar `override-sysv.d`, se avisa y no se afirma que el cambio esté activado. Durante APT con sesión abierta, una `policy-rc.d` temporal impide arranques y reinicios —incluidos los que consulta `trigger_sv` en las versiones que implementan esa comprobación— y se restaura al terminar. La interacción concreta con `trigger_sv`/`cpsv` de runit antigua sigue pendiente de validación en un equipo real.
- El teclado guarda **XKB** en `/etc/default/keyboard` (`XKBLAYOUT="latam"` para el latinoamericano) y aplica la consola con `setupcon`; no se escribe `la-latin1` como `XKBLAYOUT` ni se fuerza `loadkeys` después. En OpenRC, si existe su servicio `keymaps`, se usa también `keymap="la-latin1"` en `/etc/conf.d/keymaps`.
- La zona horaria se guarda en `/etc/localtime` y `/etc/timezone`. Si eliges conservar tu gestor, **greetd no se configura** y tu gestor actual se mantiene como fallback. En Devuan, si `tuigreet` no tiene candidato pero `greetd` sí está disponible, se puede usar el **`agreety` incluido en greetd**, únicamente con `--cmd`; si faltan `greetd` y ambos greeters y hay otro gestor, se conserva ese gestor en lugar de desactivarlo.
- **Validación funcional:** confirmada en un equipo Devuan real, incluida la instalación y el reinicio. Las pruebas automatizadas comprueban detección, plantillas, enlaces y modo diferido con mocks y complementan esa validación.

### Gentoo

- Usa **Portage** (`emerge` y `portageq`) y sincroniza los repositorios que ya tienes configurados. No añade overlays ni cambia `ACCEPT_KEYWORDS` automáticamente.
- Busca **wlroots 0.20 por slot** (`gui-libs/wlroots:0.20`). Si no está visible, compila wlroots desde fuente con las dependencias de Portage.
- **OpenRC:** crea `/etc/init.d/greetd`, habilita los servicios con `rc-update` y los administra con `rc-service`. También configura `dbus`, `seatd`, `chronyd` y el keymap en `/etc/conf.d/keymaps` (`keymap=...`). **greetd usa tty7** para no chocar con el agetty de tty1 que puede estar en `/etc/inittab`; se conserva `agetty.tty1`.
- **systemd:** reutiliza las unidades de `greetd`, `seatd` y `dbus`, y guarda el keymap en `/etc/vconsole.conf`. greetd usa tty1.
- `seatd` se instala con el USE flag **`server`** y usa el grupo **`seat`**. Si `elogind` ya está instalado se utiliza para `loginctl`; si no, no se instala testing automáticamente y tuigreet queda sin botones de apagado/reinicio.
- Los flags necesarios de `seatd`, `dbus`, PipeWire y WirePlumber se añaden de forma idempotente a `/etc/portage/package.use` (o a `zz-dwl` si es un directorio), sin sobrescribir la configuración existente. PipeWire usa **`sound-server`** y **`pipewire-alsa`**; si no se pueden activar, se avisa y no se desactivan automáticamente. WirePlumber se adapta a `elogind` o `systemd` según el init.
- Antes de cada transacción de `emerge` se ejecuta **`--pretend`**. En modo interactivo se usa `--ask` para revisar los cambios; con `DWL_NONINTERACTIVE=1` se usa `--ask=n` y la simulación queda en el log. Por defecto se prefiere **`www-client/firefox-bin`** si Portage lo muestra visible y, si no, se usa `www-client/firefox`. Con `--without-firefox` no se selecciona ningún paquete de Firefox.
- **GURU es opcional:** si ya está habilitado, se sincroniza. `lf` y `brightnessctl` solo se instalan cuando Portage los muestra visibles; suelen requerir keywords de testing. Si no lo están, se omiten con un aviso y `lf` tendrás que instalarlo aparte para `Super+R`.
- **Funtoo no está soportado:** comparte herramientas con Gentoo, pero sus repositorios y paquetes no se consideran equivalentes y el proyecto está archivado.

### Artix, Alpine y Slackware sin systemd

- **Artix:** detecta el init real (`openrc-init`, `runit-init`/`runsvdir`, `s6-svscan` o `dinit`) y instala solamente las variantes nativas `*-openrc`, `*-runit`, `*-s6` o `*-dinit` disponibles. Usa `rc-update`/`rc-service`, los directorios `/etc/runit` y `/run/runit/service`, los bundles de `/etc/s6` con `s6`, o `/etc/dinit.d` con `dinitctl`. No reutiliza el bloque systemd de Arch ni instala otro init. Si `seatd-runit`/`elogind-runit` exponen `sv/logind`, o `seatd-dinit`/`elogind-dinit` exponen el bundle `logind`, se reutiliza ese nombre en lugar de crear una activación duplicada. Se instala y administra un solo nombre de chrony (`chrony` o `chronyd`, según el paquete nativo).
- **Artix runit con una sesión abierta:** no se enlaza `default` directamente, porque `/run/runit/service` apunta al runlevel activo y runsvdir podría iniciar el servicio ya. El instalador guarda un hook por servicio en `/etc/runit/install-dwl-boot.d` y lo incluye de forma idempotente desde `/etc/runit/rc.local`, antes del próximo `runsvchdir`/`runsvdir`. La desactivación diferida usa el mismo mecanismo y no detiene el servicio actual; el helper manual sigue siendo la forma explícita de activarlo ahora.
- **Alpine:** usa `apk` y OpenRC. Los subpaquetes de servicio, como `greetd-openrc`, `seatd-openrc` y `elogind-openrc`, se solicitan solo cuando el repositorio los ofrece; si faltan, se pueden crear definiciones OpenRC locales sin pisar las nativas.
- **Slackware:** usa `slackpkg` para el repositorio configurado y `installpkg` para archivos `.txz`/`.tgz` suministrados por el administrador mediante `DWL_SLACKWARE_PACKAGES`. Las dependencias necesarias que no estén instaladas ni disponibles se señalan con un error antes de continuar; no se copian nombres de paquetes Arch. `seatd` se instala como proveedor de `libseat`, no como segundo daemon junto a `elogind`. greetd usa el mecanismo SBo `rc.4.greetd` → `rc.4.local`; el runlevel predeterminado pasa a 4 y el instalador no ejecuta `rc.greetd start`.
- En Artix, Alpine y Slackware greetd usa **tty7** para conservar el agetty de tty1. Con una sesión abierta, runit programa el arranque mediante su hook nativo `rc.local` y s6 difiere `s6 live install`; en Slackware el cambio se aplica al entrar en runlevel 4 tras reiniciar, sin arrancar greetd desde el instalador.
- Estas rutas tienen pruebas con mocks, pero **aún no están validadas en una matriz de VM con cada init y release**. No las considers una validación funcional completa hasta ejecutar esa matriz.

### Derivadas

El instalador lee `ID` e `ID_LIKE` de `/etc/os-release` y no usa una lista cerrada para Arch o Artix:

- **Arch y Artix:** cualquier derivada identificada por `ID_LIKE` con `arch` o `artix`, por un componente `arch`/`artix` en `ID`, o por las señales `arch-release`, `artix-release`, `pacman.conf` o la entrada `filesystem` de la base local de pacman se admite aunque su nombre sea desconocido. Si una derivada identificada como Arch no tiene `systemd`, debe detectar **OpenRC, runit, s6 o dinit** y usa el camino nativo de Artix; no se adivina el init. **pacman** sigue siendo obligatorio. Artix conserva sus init nativos y no se cambia a systemd.
- **Fedora:** Nobara.
- **Debian/Ubuntu:** Linux Mint, Pop!_OS, Zorin OS, elementary OS, Kali, Raspbian, KDE neon, Deepin, Kubuntu, Xubuntu, Lubuntu, Ubuntu MATE, Ubuntu Budgie y Ubuntu Studio.

La detección de una derivada **no equivale a compatibilidad probada**. Las derivadas admitidas siguen el gestor de paquetes y el camino de init de su familia, pero los nombres de paquetes, repositorios, keywords y servicios pueden variar. Antes de pedir `sudo` o actualizar índices se comprueban los requisitos de la familia, incluidos **systemd** para Arch con systemd, Fedora y Debian/Ubuntu, y la detección del init real para las derivadas Arch sin systemd.

**MX Linux** se detecta, pero no se anuncia como compatible con **sysvinit**: si no hay `systemd` activo se rechaza antes de `sudo`. **Los sistemas inmutables (ostree)**, como Fedora Silverblue o Kinoite, también se rechazan antes de `sudo` y sin instalar paquetes.

Si otra distribución tiene `ID_LIKE` de una familia ya reconocida, el instalador la identifica y explica la limitación; no instala paquetes cuando esa familia no admite la derivada. **Funtoo** se rechaza explícitamente; las derivadas de Alpine o Slackware todavía requieren reconocimiento explícito. Así, una derivada incompatible se detiene antes de `sudo`, de las actualizaciones de APT/Portage o de cualquier otra operación de instalación.

---

## Repositorios que deja activados (solo Void)

En **Void**, el instalador actualiza xbps y después activa estos repositorios antes de instalar los paquetes:

| Repositorio | Qué te permite instalar después |
|---|---|
| **nonfree** | Driver de **NVIDIA**, Steam y otros paquetes con licencia no libre |
| **multilib** | Librerías y programas de **32 bits** (los que piden Steam y Wine) |
| **multilib/nonfree** | Librerías de 32 bits con licencia no libre |

> **multilib y multilib/nonfree solo existen en x86_64 con glibc.** El instalador lo comprueba antes:
> en **musl**, **aarch64** o **i686** no activa esos repos y sigue sin ellos.

En **Arch** el instalador **no** activa `[multilib]`. Si quieres Steam, actívalo tú en `/etc/pacman.conf` (ver [Steam y drivers](#-steam-y-drivers-opcional)).

En **Fedora** el instalador no activa ningún repositorio extra (no usa RPM Fusion). Steam y los drivers NVIDIA de Fedora vienen de RPM Fusion, que activas tú.

---

## Instalación en 4 pasos

### 0. Primero instala `git`

Lo necesitas para clonar el repositorio. El propio instalador también instala `git` como dependencia, pero para descargarlo antes hace falta tenerlo.

```bash
# Void
sudo xbps-install -S git
# Arch
sudo pacman -S git nano # (habilita multilib con sudo nano /etc/pacman.conf)
# Fedora y Nobara
sudo dnf install -y git
# Debian y Devuan
sudo apt install -y git
# Gentoo
sudo emerge --sync
sudo emerge --ask dev-vcs/git
```

### 1. Clonar el repositorio

```bash
git clone https://github.com/dlycse/dwl-instalador.git
```

### 2. Entrar a la carpeta

```bash
cd dwl-instalador
```

### 3. Darle permisos de ejecución

```bash
chmod +x install-dwl.sh
```

### 4. Ejecutar el instalador

**Desde una consola que no sea la VT de greetd** (tty1, o tty7 en Gentoo OpenRC, Artix, Alpine y Slackware; por ejemplo `Ctrl` + `Alt` + `F2`, o una terminal dentro de tu escritorio actual). Si lo lanzas desde esa VT, el script no toca esa consola en caliente y programa el cambio para el reinicio.

```bash
./install-dwl.sh
```

### Componentes opcionales

En modo interactivo el instalador pregunta **“Instalar Firefox?”** y **“Instalar Nerd Fonts?”**. Responde **s** o pulsa Enter para instalar; responde **n** para omitir. También puedes indicar la omisión al lanzarlo:

```bash
# No instalar Firefox; Super+B usara otro navegador o wmenu
./install-dwl.sh --without-firefox

# No instalar ni descargar Nerd Fonts
./install-dwl.sh --without-nerd-fonts

# Ambas opciones, o mediante variables de entorno
DWL_SKIP_FIREFOX=1 DWL_SKIP_NERD_FONTS=1 ./install-dwl.sh
```

Omitir Firefox **no desinstala** un navegador que ya tengas ni elimina `Super+B`. El instalador busca navegadores principales ya instalados (Chromium, Chrome, Brave, Opera, Vivaldi, Edge y otros) y usa el primero disponible; si Firefox se omite, prioriza esas alternativas. Si solo existe Firefox ya instalado, puede usarlo. Si no encuentra ningún navegador, `Super+B` abre `wmenu-run` y se muestra un aviso.

**Si omites Nerd Fonts, la barra y la terminal se verán peor estéticamente**, porque pueden faltar sus iconos. Omitirla tampoco elimina fuentes existentes: si no hay Nerd Fonts, dwlb y foot usan JetBrains Mono normal cuando está disponible y, en caso contrario, `monospace`. Nerd Fonts no es necesaria para compilar dwl.

> **Modo no interactivo:** define `DWL_NONINTERACTIVE=1` para que el instalador
> use los valores por defecto (teclado `latam`, zona `America/Bogota`, sin kernel
> nuevo, conservar el gestor de sesión actual) y no haga preguntas. Es útil para
> automatizar la instalación (p. ej. dentro de la ISO). Sin opciones de omisión,
> Firefox y Nerd Fonts se instalan por defecto; las opciones anteriores se pueden
> combinar con este modo.
>
> ```bash
> DWL_NONINTERACTIVE=1 ./install-dwl.sh
> # o, por ejemplo, sin Firefox:
> DWL_NONINTERACTIVE=1 DWL_SKIP_FIREFOX=1 ./install-dwl.sh
> ```
>
> `./install-dwl.sh --help` muestra el uso y sale sin tocar el sistema.

> Si tu copia del archivo tiene otro nombre, usa ese nombre en los pasos 3 y 4.

---

## ❓ Qué te va a preguntar el instalador

En este orden:

| Pregunta | Opciones |
|---|---|
| **Espacio libre** | Solo pregunta si hay menos de 20 GB libres en `/`: `s` para continuar, `N` para cancelar |
| **Teclado** | `1` Inglés (us) · `2` Español de España (es) · `3` Latinoamericano (latam) — por defecto `3` |
| **País o zona horaria** | Escribe tu país (`Colombia`, `México`, `Costa Rica`, `Argentina`, `España`, `Chile`, `Perú`…) o la zona directa (`America/Bogota`). Por defecto `America/Bogota` |
| **Instalar Firefox?** *(opcional)* | `s` o Enter (por defecto) lo instala; `n` lo omite y `Super+B` usa otro navegador disponible o `wmenu` |
| **Instalar Nerd Fonts?** *(opcional)* | `s` o Enter (por defecto) la instala; `n` la omite y la barra y la terminal se verán peor estéticamente |
| **Kernel** *(solo Void)* | Pregunta si buscar e instalar el **kernel más reciente** de los repos. Si hay una serie nueva, se instala **junto** al actual (no lo reemplaza) y se activa al reiniciar |
| **Gestor de sesión** *(si ya tienes uno)* | Pregunta si cambiarlo por **greetd + tuigreet**. `N` (por defecto) lo conserva y tendrás que elegir **dwl** en su menú. Si lo cambias y tienes una sesión gráfica abierta, el cambio se aplica **al reiniciar** |

---

## 🔁 Al terminar: **REINICIA** (importante)

```bash
sudo reboot
```

El reinicio **no es opcional**: los grupos nuevos (`_seatd` o `seat` y `video`) solo se aplican al volver a iniciar sesión, y **sin ellos dwl no puede abrir la GPU ni el teclado/ratón**.

> Si elegiste instalar un kernel nuevo, es incluso mas necesario.

### Cuando vuelvas a arrancar

- **Con greetd + tuigreet:** verás **tuigreet** (una pantalla de login en texto, en la **tty 1**, o en la **tty 7** si usas Gentoo OpenRC, Artix, Alpine o Slackware). Escribe tu usuario y contraseña.
- **Si conservaste tu gestor de sesión:** entra con él y elige **dwl** en el menú de sesiones.

| Tecla (tuigreet) | Acción |
|---|---|
| `F2` | Cambiar el comando de la sesión |
| `F3` | Elegir otra sesión |
| `F12` | Menú de apagar / reiniciar — **solo si hay `loginctl` usable** (en Void o Gentoo OpenRC sin elogind no aparece) |

> ℹ️ Con greetd, las consolas `tty2`…`tty6` siguen con `agetty` normal. En Gentoo OpenRC, Artix, Alpine y Slackware, greetd usa `tty7` y se conserva el agetty de tty1.

---

## 🎮 Steam y drivers (opcional)

Esto **no** lo instala el instalador.

### Void

Como ya dejó los repositorios activados, es un comando:

```bash
# Steam  (más gamemode, gamescope o mono si los quieres)
sudo xbps-install -Sy steam
sudo xbps-install -Sy gamemode gamescope mono     # opcionales

# Driver NVIDIA  (+ el modeset, imprescindible en Wayland)
sudo xbps-install -Sy nvidia nvidia-libs-32bit
echo "options nvidia-drm modeset=1" | sudo tee /etc/modprobe.d/nvidia-drm-modeset.conf

# Driver AMD
sudo xbps-install -Sy mesa-dri mesa-vulkan-radeon mesa-dri-32bit \
    mesa-vulkan-radeon-32bit linux-firmware-amd vulkan-loader

# Driver Intel
sudo xbps-install -Sy mesa-dri mesa-vulkan-intel mesa-dri-32bit \
    mesa-vulkan-intel-32bit intel-video-accel vulkan-loader
```

### Arch

En Arch, Steam necesita el repositorio **`[multilib]`** activado en `/etc/pacman.conf` (descomenta las dos líneas de `[multilib]`), y luego:

```bash
sudo pacman -Syu steam
# Driver AMD / Intel (Mesa ya viene con el instalador)
sudo pacman -S vulkan-radeon lib32-vulkan-radeon     # AMD
sudo pacman -S vulkan-intel lib32-vulkan-intel       # Intel
# Driver NVIDIA
sudo pacman -S nvidia-open nvidia-utils lib32-nvidia-utils
```

Para NVIDIA en Arch, activa el modeset del kernel con `nvidia_drm.modeset=1` (ver la [wiki de Arch](https://wiki.archlinux.org/title/NVIDIA#DRM_kernel_mode_setting)).

### Fedora y Nobara

Steam y el driver NVIDIA están en **RPM Fusion**. Son comandos estándar de Fedora; el instalador no los ejecuta:

```bash
# 1. Activar RPM Fusion (free y nonfree)
sudo dnf install -y https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$(rpm -E %fedora).noarch.rpm \
    https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$(rpm -E %fedora).noarch.rpm

# 2. Steam
sudo dnf install -y steam

# 3a. Driver NVIDIA (akmod compila el módulo; tarda unos minutos y luego reinicia)
sudo dnf install -y akmod-nvidia

# 3b. Driver AMD / Intel: Mesa ya viene en Fedora (32 bits para Steam)
sudo dnf install -y mesa-vulkan-drivers mesa-vulkan-drivers.i686
```

Para NVIDIA en Fedora, el modeset de Wayland se activa con `nvidia-drm.modeset=1` (ver la [documentación de RPM Fusion](https://rpmfusion.org/Howto/NVIDIA)).

### Debian

Steam y los drivers vienen de los repositorios oficiales de Debian (sección `non-free` para NVIDIA). Consulta la documentación de Debian para los drivers de NVIDIA.

### Comprobar la GPU

```bash
lspci -nn | grep -iE 'vga|3d controller|display controller'
```

Notas rápidas:

- **Después de instalar un driver de GPU, reinicia.** El módulo solo se carga al arrancar.
- **Portátiles híbridos (Intel/AMD + NVIDIA):** no hay `prime-run`. Para lanzar algo con la GPU dedicada, usa las variables a mano:
  ```bash
  __NV_PRIME_RENDER_OFFLOAD=1 __VK_LAYER_NV_optimus=NVIDIA_only \
  __GLX_VENDOR_LIBRARY_NAME=nvidia steam
  ```
  y en las opciones de lanzamiento de un juego de Steam pon eso mismo antes de `%command%`.

---

## ⌨️ Atajos principales

La tecla **Super** es la de Windows (⌘ en teclados de Mac). Lista completa en **`~/Atajos.txt`** (`nano ~/Atajos.txt`).

| Atajo | Acción |
|---|---|
| `Super` + `D` | Lanzador (**wmenu**) |
| `Super` + `Enter` / `Super` + `T` | Terminal (**foot**) |
| `Super` + `B` | Navegador principal detectado; si no hay ninguno, `wmenu-run` |
| `Super` + `R` | Gestor de archivos (**lf**) |
| `Super` + `Q` | Cerrar ventana |
| `Super` + `J` / `K` | Siguiente / anterior ventana |
| `Super` + `H` / `L` | Achicar / agrandar el área maestra |
| `Super` + `Space` | Alterna entre **mosaico** y **monocle** (una ventana a pantalla completa, sin superposiciones) |
| `Super` + `F` | **Maximizar / restaurar** la ventana (pulsa de nuevo para volver al mosaico) |
| `Super` + `Shift` + `F` | Pantalla completa (igual que `Super` + `F`) |
| `Super` + `W` | Ocultar / mostrar la **barra** |
| `Super` + `Shift` + `W` | Mover la barra arriba / abajo |
| `Super` + `1`…`9` | Ir a ese tag |
| `Super` + `Shift` + `1`…`9` | Mover la ventana a ese tag |
| `Super` + `Ctrl` + `1`…`9` | Mostrar / ocultar ese tag |
| `Super` + `Tab` | Volver al tag anterior |
| `Super` + `0` | Ver **todos** los tags a la vez |
| `Super` + `,` / `Super` + `.` | Monitor anterior / siguiente |
| `Ctrl` + `Alt` + `F1`…`F12` | Cambiar de consola (tty) — **no lo borres**, es tu salida de emergencia |
| `Super` + `Shift` + `E` | **Cerrar la sesión** |
| `Super` + `Shift` + `Q` | Cerrar la sesión |
| `Ctrl` + `Alt` + `Backspace` | Cerrar la sesión (alternativo) |

**Mosaico siempre:** dwl no tiene atajos para poner ventanas en flotante. Algunas ventanas, como los diálogos de una aplicación, pueden aparecer flotantes porque así lo decide dwl.

**Con el ratón:** `Super` + rueda sube/baja el volumen.

---

## Personalizar tu escritorio

| Archivo | Qué cambia | Cómo se aplica |
|---|---|---|
| `~/dwl/config.h` | **Atajos**, colores, reglas de ventanas, teclado | `dwl-rebuild` (Fedora y Nobara) o `cd ~/dwl && sudo make clean install` (Void, Arch, Debian y Gentoo) |
| `~/.config/dwlb/config` | Fuente, colores y tags (1–9) de la **barra** (una opción por línea) | Solo reinicia la sesión (no recompila) |
| `~/.config/foot/foot.ini` | Colores y transparencia de la **terminal** (si ya existía, se guarda como `foot.ini.bak`) | Solo abre una terminal nueva |
| `/usr/local/bin/dwlb-status` | Los bloques de estado de la barra (CPU, RAM, batería, volumen) | Solo reinicia la sesión |
| `~/dwlb/config.h` | Valores compilados de dwlb | `dwlb-rebuild` |
| `~/.config/lf/lfrc` | Gestor de archivos `lf` | Al reabrir `lf` |
| `/usr/local/bin/dwl-session` | Variables y programas que arrancan con la sesión | Al reiniciar la sesión |
| `/etc/greetd/config.toml` | Pantalla de login (greetd + tuigreet) | Reinicia según el init: `sudo sv restart greetd` (Void/Devuan runit), `sudo rc-service greetd restart` (OpenRC), `sudo service greetd restart` (Devuan sysvinit) o `sudo systemctl restart greetd` (systemd) |

### Ejemplo: cambiar un atajo de teclado

```bash
nano ~/dwl/config.h                  # 1. edita la tecla
dwl-rebuild                          # 2. recompila e instala (Fedora y Nobara)
# En Void, Arch, Debian y Gentoo, en vez de dwl-rebuild:  cd ~/dwl && sudo make clean install
# 3. Super + Shift + E para salir y vuelve a entrar
```

> En **Fedora y Nobara** usa siempre `dwl-rebuild`: `make install` volvería a instalar el binario real en el lugar del envoltorio `dwl` y la sesión dejaría de abrir.

> Para dwlb, usa `dwlb-rebuild` (deja el instalador), que hace lo mismo desde `~/dwlb`.

### Cambiar el fondo de pantalla

El fondo es `~/Pictures/wallpaper.jpg` (lo aplica **swaybg**).

1. Copia tu imagen a `~/Pictures/`.
2. Renómbrala a **`wallpaper.jpg`**.

```bash
cp /ruta/de/mi-fondo.png ~/Pictures/wallpaper.jpg
```

> Solo cambia el **nombre**: el contenido puede ser PNG u otro formato, no hace falta convertirlo.

### Diagnóstico de la sesión

Si algo no arranca al entrar a dwl, comprueba desde otra tty:

```bash
pgrep -af 'dwl|dwlb|dwl-status-runner|swaybg'
ls -l /usr/local/share/dwl/ipc       # marca si el instalador compilo IPC
cat ~/.cache/dwl-runner.log 2>/dev/null  # disponible en Fedora/Nobara
```

El runner recibe en `stdin` el pipe de estado de `dwl`. Sin IPC, `dwlb` lo
consume directamente; con IPC, un drenaje separado lo consume porque `dwlb`
no lee `stdin`. Ocultar o mover la barra usa su socket, no `pkill`, para no
interrumpir ese lector. Si la pantalla queda solo con fondo y cursor, guarda
la salida de `pgrep`, el log de `greetd` y el init/distribución: la captura no
identifica por sí sola si falló `greetd`, `dwl`, el runner, `dwlb` o `swaybg`.
Las pruebas con mocks no sustituyen esa validación en el equipo.

---

## 🩺 Si algo falla

| Problema | Solución |
|---|---|
| dwl no arranca / pantalla en negro | Reinicia de verdad: `sudo reboot`. Casi siempre son los grupos `_seatd`/`seat`/`video` sin aplicar |
| No puedes moverte / se colgó | `Ctrl` + `Alt` + `F2` para ir a una consola y ahí `sudo reboot` |
| `tuigreet` no aparece | Está en la **tty 1**, o en la **tty 7** en Gentoo OpenRC, Artix, Alpine y Slackware. Mira el estado: Void/Devuan runit `sudo sv status greetd` · OpenRC `sudo rc-service greetd status` · Artix s6 `sudo s6 live status greetd` · Artix dinit `sudo dinitctl is-started greetd` · Slackware revisa `rc.4.local` y `inittab` y reinicia en runlevel 4 · Devuan sysvinit `sudo service greetd status` · systemd `systemctl status greetd` |
| Vuelve el gestor de sesión viejo tras reiniciar (lightdm, gdm, sddm) | Desactívalo: `systemctl disable <gestor>` (Arch, Fedora, Debian y Gentoo systemd), `sudo rc-update del <gestor> default` (Gentoo OpenRC) o `sudo rm /var/service/<gestor>` (Void), y luego `sudo reboot` |
| El instalador termina con `greetd NO arranco` | Revisa el log: Void `sudo tail -n 30 /var/log/greetd/current` · Gentoo OpenRC `sudo tail -n 30 /var/log/greetd.err.log` · Arch, Fedora, Debian y Gentoo systemd `journalctl -u greetd -b` |
| El instalador se detiene con `Este instalador necesita systemd` | En Devuan se detecta y usa el init activo (sysvinit, OpenRC o runit), sin instalar systemd. Artix, Alpine y Slackware usan sus init nativos; Gentoo OpenRC también es compatible. Una derivada Arch sin systemd necesita un init nativo reconocido; las demás derivadas no reconocidas se rechazan antes de instalar paquetes |
| SDDM o GDM no muestran dwl | Revisa que exista `/usr/share/wayland-sessions/dwl.desktop`. Si no aparece, vuelve a ejecutar el instalador |
| Fedora / Nobara: la sesión dwl no abre o se queda en negro | Comprueba `ls -l /usr/local/bin/dwl /usr/local/bin/dwl-bin`. `dwl` debe pesar unos 47 bytes (envoltorio) y `dwl-bin` unos 300 KB. Si `dwl-bin` es muy pequeño, vuelve a compilar con `dwl-rebuild` |
| Arch: `error: no se ha encontrado el paquete` | Ya no debería pasar: el instalador comprueba cada paquete antes de instalarlo y solo omite los que no existen. Verás un aviso `No estan en los repos, se omiten: …` |
| Arch: `wlroots` no está en los repos | Busca `wlroots0.20`. Si no está disponible, compila la serie 0.20 desde fuente; no sustituye por 0.19, 0.18 ni por el pkg-config genérico |
| Gentoo: Portage no muestra un paquete | Ejecuta `sudo emerge --sync` y revisa que el repositorio y las keywords estén configurados. El instalador no cambia `ACCEPT_KEYWORDS` ni añade GURU por ti |
| Gentoo OpenRC: `greetd` no arranca | Comprueba `sudo rc-status -a`, `sudo rc-service greetd status` y `sudo tail -n 30 /var/log/greetd.err.log` |
| Arch: `[colors]: invalid section name` en foot | Usa una versión del instalador igual o posterior a la 1.0.20, o cambia en `~/.config/foot/foot.ini` la línea `[colors]` por `[colors-dark]` |
| Fedora: `Falta 'patch'` o la barra no marca el tag activo | `sudo dnf install -y patch perl-interpreter` y vuelve a correr el instalador |
| Fedora: `No se instalo: lf` (o `greetd`, `tuigreet`) | Instálalo a mano con `sudo dnf install <paquete>` o desde un COPR. Mira el nombre exacto con `dnf search <paquete>` |
| Fedora: la barra no tiene iconos o usa otra fuente | Si usaste `--without-nerd-fonts`, es el comportamiento previsto. Para recuperar los iconos, vuelve a ejecutarlo sin esa opción o instala JetBrainsMono Nerd Font en `~/.local/share/fonts` y ejecuta `fc-cache -f` |
| Fedora: greetd o tuigreet fallan al arrancar | Revisa SELinux con `sudo ausearch -m avc -ts recent` y el log con `journalctl -u greetd -b` |
| Falla al instalar los paquetes en **musl** o **aarch64** (Void) | Esos sistemas **no tienen** repositorio multilib: el instalador ya lo tiene en cuenta; si aun así falla, quita `void-repo-nonfree void-repo-multilib void-repo-multilib-nonfree` de la línea de `xbps-install` y vuelve a ejecutarlo |
| `steam` no aparece en XBPS | Resincroniza (`sudo xbps-install -Sy`) y comprueba los repos con `xbps-query -Rs steam` |
| Debian: la barra no muestra el volumen (`VOL 0%`) | Con la 1.0.23 o posterior ya se instala `pipewire-bin`. En versiones anteriores: `sudo apt install pipewire-bin wireplumber` y cierra sesión. Comprueba con `wpctl get-volume @DEFAULT_AUDIO_SINK@` |
| El audio no va | Void `sudo sv status seatd pipewire` · Arch, Fedora y Debian `systemctl --user status pipewire wireplumber` · Gentoo: reinicia la sesión y comprueba `wpctl get-volume @DEFAULT_AUDIO_SINK@`; revisa los USE flags `sound-server` y `pipewire-alsa` |
| La barra no marca el tag activo ni `[]=` | El parche IPC de dwl no se aplicó o no compiló (mira el aviso al instalar; en Fedora suele ser `patch` sin instalar). Sin él, la barra usa `-no-ipc` y los clics en los tags no funcionan. Usa `Super` + `1`…`9` |
| Super+M o Super+Shift+T siguen cambiando el layout | Tu instalación es anterior a la 1.0.21. Vuelve a ejecutar el instalador y revisa `grep -n 'XKB_KEY_m' ~/dwl/config.h` (debe salir vacío) |

---

## Pruebas

```bash
sh tests/devuan-tests.sh
sh tests/gentoo-tests.sh
sh tests/distro-tests.sh
sh tests/nonsystemd-tests.sh
sh tests/slackware-tests.sh
sh tests/session-tests.sh
sh tests/source-tests.sh
```

Las pruebas no necesitan root ni instalan paquetes. La suite `session-tests.sh`
verifica con `dash` y `bash` que `dwlb -no-ipc` recibe el pipe de estado y que
el drenaje de `-ipc` lo consume, además de que los controles de la barra no
matan el proceso. La suite de Devuan cubre la detección de sysvinit, OpenRC con sysvinit como PID 1 y runit; los comandos de servicio; las plantillas greetd y el respaldo `agreety`; los enlaces runit; los overrides que impiden la emulación SysV; el modo diferido sin llamar a `sv`, `trigger_sv` o `rc-service`; las simulaciones APT con `libsystemd0`, PipeWire/WirePlumber y cambios de init; el keymap XKB y la conservación de servicios nativos. La suite de Gentoo comprueba los helpers de USE flags, la vista previa de `emerge`, la selección y omisión de Firefox, la detección de navegador para `Super+B`, el filtrado de paquetes opcionales, la selección de fuente y el VT. La suite de distribuciones comprueba las familias, las derivadas Arch/Artix conocidas y desconocidas, el fallback con metadatos de pacman, los requisitos de systemd/gestores/init, el rechazo de MX Linux sin systemd y de sistemas ostree, y que las derivadas incompatibles se rechazan antes de llamar a `sudo`, a un gestor de paquetes o a comandos de red. La suite `nonsystemd-tests.sh` cubre los cuatro init de Artix, Alpine OpenRC, los scripts y el runlevel de Slackware, la reutilización de aliases y bundles nativos (`logind`, `chrony`/`chronyd`), los hooks diferidos de runit y la conservación de hooks personalizados de Slackware. La suite `slackware-tests.sh` comprueba `slackpkg`, `installpkg`, las dependencias obligatorias y opcionales, y que `loginctl` no se confunde con elogind. CI ejecuta estas suites con `dash` y `bash`, además de las comprobaciones de sintaxis; ShellCheck queda como revisión informativa.

**Validación funcional en Devuan real:** confirmada mediante instalación y reinicio. Las pruebas con mocks complementan esa validación, pero no sustituyen una prueba en otras versiones o configuraciones de init. **Gentoo, Artix, Alpine, Slackware y las derivadas Arch/Artix:** las pruebas con mocks no sustituyen una VM limpia con cada init y release; esa validación sigue pendiente. Las pruebas con mocks no sustituyen una matriz de instalaciones en máquina virtual por familia e init; por tanto, «admitida» no significa «probada» para todas las configuraciones y la compatibilidad de derivadas sigue sujeta a validación en cada sistema. Funtoo y los sistemas inmutables ostree no están soportados.

---

## 🔗 Proyectos usados

Este instalador no reinventa nada: une y configura proyectos existentes.

| Proyecto | Enlace |
|---|---|
| **dwl** — compositor (dwm para Wayland) | https://codeberg.org/dwl/dwl |
| **dwlb** — la barra *(autor: kolunmi)* | https://github.com/kolunmi/dwlb |
| **lf** — gestor de archivos en terminal | https://github.com/gokcehan/lf |
| **foot** — terminal | https://codeberg.org/dnkl/foot |
| **wmenu** — lanzador | https://codeberg.org/adnano/wmenu |
| **greetd / tuigreet** — inicio de sesión | https://git.sr.ht/~kennylevinsen/greetd |
| **swaybg** — fondo de pantalla | https://github.com/swaywm/swaybg |
| **grim** — capturas | https://github.com/emersion/grim |

> 💡 ¿Quieres saber más de la barra? `man 1 dwlb` o visita https://github.com/kolunmi/dwlb

---

*Hecho para Void Linux, Arch Linux, Fedora, Nobara, Debian, Devuan, Gentoo, Artix, Alpine y Slackware, con las limitaciones de validación descritas arriba. Funtoo, los sistemas ostree y las derivadas de otras familias no reconocidas no están soportados. Si encuentras un error, abre un issue en el repositorio.*
