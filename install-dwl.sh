#!/bin/sh
# ============================================================
# install-dwl v1.0.47 — Wayland con dwl + dwlb (Void, Arch, Fedora, Debian, Gentoo, Devuan, Artix, Alpine y Slackware)
# ============================================================
set +e

VERSION="1.0.47"
BUILD="revision: derivadas Arch y Artix sin lista cerrada"

DWL_SKIP_FIREFOX=${DWL_SKIP_FIREFOX:-0}
DWL_SKIP_NERD_FONTS=${DWL_SKIP_NERD_FONTS:-0}

usage(){
  cat <<'USO'
Uso: ./install-dwl.sh [--without-firefox] [--without-nerd-fonts] [--help]

Instala dwl + dwlb en Void, Arch, Fedora/Nobara, Debian/Ubuntu, Gentoo, Devuan,
Artix, Alpine y Slackware. Admite cualquier derivada Arch/Artix identificada por
ID, ID_LIKE o las señales de pacman; no es compatibilidad universal garantizada.
Devuan admite sysvinit, OpenRC y runit. Artix usa OpenRC, runit, s6 o
dinit; Alpine usa OpenRC; Slackware usa pkgtools y scripts rc.d. No se instala ni
cambia el init activo. Funtoo y los sistemas inmutables (ostree) no estan soportados;
las derivadas incompatibles se explican antes de pedir sudo o instalar paquetes.
MX Linux requiere systemd; con sysvinit se rechaza.
Es interactivo: pregunta teclado, zona horaria, kernel (Void), si instalar
Firefox y Nerd Fonts, y gestor de sesion. Sin Nerd Fonts, la barra y la
terminal se veran peor esteticamente.
Requiere sudo y conexion a internet. Al terminar pide reiniciar.

Opciones:
  --without-firefox       No instala Firefox; Super+B usara otro navegador
                          existente o wmenu si no hay ninguno.
                          No desinstala un Firefox que ya exista.
  --without-nerd-fonts    No instala ni descarga Nerd Fonts. Sin sus iconos,
                          la barra y la terminal se veran peor esteticamente;
                          si no hay otra fuente, dwlb y foot usan monospace.
  --help, -h              Muestra este texto y sale sin tocar el sistema.

Variables útiles (opcionales):
  DWL_SKIP_FIREFOX=1      Equivale a --without-firefox.
  DWL_SKIP_NERD_FONTS=1   Equivale a --without-nerd-fonts.
  DWL_NONINTERACTIVE=1    Responde con los valores por defecto (teclado latam,
                          America/Bogota, sin kernel nuevo y conservar el gestor
                          de sesión actual); no omite los componentes opcionales
                          salvo que uses las opciones o variables anteriores.
  DWL_SLACKWARE_PACKAGES= Rutas de .txz/.tgz locales para Slackware; se instalan
                          con installpkg antes de comprobar las dependencias.
USO
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --without-firefox|--skip-firefox)
      DWL_SKIP_FIREFOX=1
      shift
      ;;
    --without-nerd-fonts|--without-nerd-font|--skip-nerd-fonts)
      DWL_SKIP_NERD_FONTS=1
      shift
      ;;
    *)
      printf 'Opcion no reconocida: %s\n' "$1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

# Rutas reales por defecto. Los prefijos permiten probar las funciones Devuan
# contra un root temporal y la deteccion con os-release/systemd/ostree ficticios,
# sin instalar paquetes ni tocar el sistema.
DWL_DEVUAN_ETC=${DWL_DEVUAN_ETC:-/etc}
DWL_DEVUAN_VAR=${DWL_DEVUAN_VAR:-/var}
DWL_DEVUAN_USR=${DWL_DEVUAN_USR:-/usr}
DWL_DEVUAN_LOCAL=${DWL_DEVUAN_LOCAL:-/usr/local}
DWL_DEVUAN_RUN=${DWL_DEVUAN_RUN:-/run}
DWL_DEVUAN_PROC=${DWL_DEVUAN_PROC:-/proc}
DWL_DEVUAN_SBIN=${DWL_DEVUAN_SBIN:-/sbin}
DWL_OS_RELEASE=${DWL_OS_RELEASE:-/etc/os-release}
DWL_SYSTEMD_DIR=${DWL_SYSTEMD_DIR:-/run/systemd/system}
DWL_OSTREE_BOOTED=${DWL_OSTREE_BOOTED:-/run/ostree-booted}
# Senales de un sistema Arch/Artix cuando ID_LIKE esta vacio o es desconocido.
# Los prefijos son para las pruebas; no cambian los paquetes ni el sistema.
DWL_ARCH_RELEASE=${DWL_ARCH_RELEASE:-/etc/arch-release}
DWL_ARTIX_RELEASE=${DWL_ARTIX_RELEASE:-/etc/artix-release}
DWL_PACMAN_CONF=${DWL_PACMAN_CONF:-/etc/pacman.conf}
DWL_PACMAN_DB=${DWL_PACMAN_DB:-/var/lib/pacman/local}
# Rutas del init nativo de Artix, Alpine y Slackware. Los prefijos son
# exclusivamente para las pruebas con un root temporal; el instalador usa /etc,
# /run, /var, /usr y /sbin de forma predeterminada.
DWL_NATIVE_ETC=${DWL_NATIVE_ETC:-/etc}
DWL_NATIVE_RUN=${DWL_NATIVE_RUN:-/run}
DWL_NATIVE_VAR=${DWL_NATIVE_VAR:-/var}
DWL_NATIVE_USR=${DWL_NATIVE_USR:-/usr}
DWL_NATIVE_LOCAL=${DWL_NATIVE_LOCAL:-/usr/local}
DWL_NATIVE_SBIN=${DWL_NATIVE_SBIN:-/sbin}
DWL_NATIVE_LIB=${DWL_NATIVE_LIB:-/lib}
DWL_NATIVE_LIB64=${DWL_NATIVE_LIB64:-/lib64}
DWL_NATIVE_PROC=${DWL_NATIVE_PROC:-/proc}

APT_LOCK="-o DPkg::Lock::Timeout=900"
TIMEOUT_BIN="$(command -v timeout 2>/dev/null || true)"
# sudo con red de seguridad: si algo se cuelga (p.ej. pidiendo password),
# se mata a los 25 s en vez de esperar para siempre.
srun(){ if [ -n "$TIMEOUT_BIN" ]; then "$TIMEOUT_BIN" 25 sudo "$@"; else sudo "$@"; fi; }

# ---------- Estetica: solo visual, no cambia la logica ----------
# Colores 24-bit solo si la salida es una terminal (en logs/tuberias, texto plano).
if [ -t 1 ]; then
  ESC="$(printf '\033')"
  R="${ESC}[0m"; B="${ESC}[1m"; DIM="${ESC}[2m"
  RED="${ESC}[38;2;255;45;61m"; CYAN="${ESC}[38;2;119;226;242m"
  YEL="${ESC}[38;2;255;214;31m"; GRN="${ESC}[38;2;90;230;130m"; GREY="${ESC}[38;2;120;120;130m"
else
  R=""; B=""; DIM=""; RED=""; CYAN=""; YEL=""; GRN=""; GREY=""
fi
line(){ printf "%s%s%s\n" "$RED" "────────────────────────────────────────────────────────────" "$R"; }
# hdr TITULO: caja cyan de ancho fijo. El titulo va en ASCII (sin tildes)
# porque en sh ${#var} cuenta bytes y el ancho de la caja depende de eso.
hdr(){
  _pad=$((59 - 13 - ${#1})); [ "$_pad" -lt 1 ] && _pad=1
  printf "\n%s%s  ╔═══════════════════════════════════════════════════════════╗\n" "$CYAN" "$B"
  printf "  ║   ▓▒░  %s  ░▒▓%*s║\n" "$1" "$_pad" ""
  printf "  ╚═══════════════════════════════════════════════════════════╝%s\n" "$R"
}
banner(){
  printf "%s%s" "$RED" "$B"
  cat <<'BANNER'
  █▀▄ █░█░█ █░░
  █▄▀ ▀▄▀▄▀ █▄▄
BANNER
  printf "%s░▒▓ INSTALADOR DE DWL · WAYLAND ▓▒░%s\n" "$CYAN" "$R"
  printf "%s  v%s · %s%s\n" "$GREY" "$VERSION" "$BUILD" "$R"
  printf "%s  by %s%s%s\n" "$GREY" "$CYAN" "dlycse" "$R"
  line
}
info(){ printf "%s▸%s %s\n" "$CYAN" "$R" "$1"; }
warn(){ printf "  %s⚠%s %s\n" "$YEL" "$R" "$1"; }
ok(){   printf "  %s✓%s %s\n" "$GRN" "$R" "$1"; }
err(){  printf "  %s✗%s %s\n" "$RED" "$R" "$1"; exit 1; }
confirm(){
  # En modo no interactivo (DWL_NONINTERACTIVE=1) responde NO por defecto
  # (comportamiento conservador: no toma acciones que el usuario no pidio).
  if [ "${DWL_NONINTERACTIVE:-0}" = "1" ]; then
    printf "  %s[?]%s %s [s/N]: (no interactivo -> NO)\n" "$CYAN" "$R" "$1"
    return 1
  fi
  printf "  %s[?]%s %s [s/N]: " "$CYAN" "$R" "$1"
  read -r ANS
  case "$ANS" in s|S|y|Y|si|SI|yes|YES) return 0;; *) return 1;; esac
}

confirm_install(){
  # Pregunta de instalacion: Enter/s instala; n omite. En modo no interactivo
  # se instala por defecto, salvo que quien lo invoca ya pidio la omision.
  if [ "${DWL_NONINTERACTIVE:-0}" = "1" ]; then
    printf "  %s[?]%s %s [S/n]: (no interactivo -> SI)\n" "$CYAN" "$R" "$1"
    return 0
  fi
  printf "  %s[?]%s %s [S/n]: " "$CYAN" "$R" "$1"
  while :; do
    ANS=""
    read -r ANS
    case "$ANS" in
      ''|s|S|y|Y|si|SI|sí|SÍ|yes|YES) return 0 ;;
      n|N|no|No|NO) return 1 ;;
      *) printf 'Responde s (si) o n (no).\n' ;;
    esac
  done
}

# Descarga una fuente sin continuar si git no la crea. Los intentos y la pausa
# son parametros para poder probar la recuperacion sin esperar en las pruebas.
clone_source_with_retry(){
  _csr_name=$1
  _csr_url=$2
  _csr_attempts=${3:-2}
  _csr_delay=${4:-5}
  _csr_attempt=1
  while [ "$_csr_attempt" -le "$_csr_attempts" ]; do
    if [ "$_csr_attempt" -gt 1 ]; then
      warn "La descarga de $_csr_name falló; reintentando ($_csr_attempt de $_csr_attempts)..."
      sleep "$_csr_delay"
    fi
    if sudo -u "$REAL_USER" git clone "$_csr_url" "$_csr_name"; then
      [ -d "$_csr_name" ] && return 0
      warn "git clone termino sin crear el directorio $_csr_name"
    fi
    _csr_attempt=$((_csr_attempt + 1))
  done
  return 1
}

# Clona en un directorio temporal perteneciente al usuario y lo movera al
# destino definitivo con sudo. Asi un HOME propiedad de root no obliga a
# ejecutar git clone (y sus filtros) como root.
clone_source_to_home(){
  _csh_name=$1
  _csh_url=$2
  _csh_dest=$3
  _csh_attempts=${4:-2}
  _csh_delay=${5:-5}
  _csh_stage=$(sudo -u "$REAL_USER" mktemp -d "${TMPDIR:-/tmp}/dwl-source.XXXXXX" 2>/dev/null) || {
    warn "No se pudo crear un directorio temporal para $_csh_name; revisa TMPDIR y permisos."
    return 1
  }
  if ! (CDPATH= cd -- "$_csh_stage" && \
        clone_source_with_retry "$_csh_name" "$_csh_url" "$_csh_attempts" "$_csh_delay"); then
    sudo -u "$REAL_USER" rm -rf "$_csh_stage"
    return 1
  fi
  if [ -e "$_csh_dest" ]; then
    warn "El destino $_csh_dest ya existe; no se sobrescrira."
    sudo -u "$REAL_USER" rm -rf "$_csh_stage"
    return 1
  fi
  if ! sudo mkdir -p "${_csh_dest%/*}" || ! sudo mv "$_csh_stage/$_csh_name" "$_csh_dest"; then
    warn "No se pudo mover $_csh_name a $_csh_dest; revisa los permisos de ${_csh_dest%/*}."
    sudo -u "$REAL_USER" rm -rf "$_csh_stage"
    return 1
  fi
  sudo -u "$REAL_USER" rm -rf "$_csh_stage"
  [ -d "$_csh_dest" ]
}

# Deja el repositorio exactamente en el commit fijado. Un clone normal puede
# no contener un commit que ya no esta en ninguna rama; el fetch por SHA lo
# recupera sin aceptar silenciosamente otra version. Quien la invoque debe
# abortar si falla: compilar la rama por defecto produce binarios incompatibles.
checkout_source_commit(){
  _csc_commit=$1
  _csc_name=$2
  if ! sudo -u "$REAL_USER" git cat-file -e "${_csc_commit}^{commit}" 2>/dev/null; then
    if ! sudo -u "$REAL_USER" git fetch -q origin "$_csc_commit" 2>/dev/null; then
      warn "No se pudo obtener $_csc_name en $_csc_commit"
      return 1
    fi
  fi
  if ! sudo -u "$REAL_USER" git cat-file -e "${_csc_commit}^{commit}" 2>/dev/null; then
    warn "El commit $_csc_commit de $_csc_name sigue sin estar disponible"
    return 1
  fi
  if ! sudo -u "$REAL_USER" git checkout -q --detach "$_csc_commit" 2>/dev/null; then
    warn "No se pudo fijar $_csc_name en $_csc_commit"
    return 1
  fi
  _csc_head=$(sudo -u "$REAL_USER" git rev-parse HEAD 2>/dev/null) || {
    warn "No se pudo verificar el HEAD de $_csc_name"
    return 1
  }
  if [ "$_csc_head" != "$_csc_commit" ]; then
    warn "El HEAD de $_csc_name es $_csc_head, no $_csc_commit"
    return 1
  fi
  return 0
}

DWLB_FONT_SIZE=10
KB_LAYOUT="latam"
KB_CONSOLE="la-latin1"

[ -t 1 ] && clear 2>/dev/null
banner
printf "  %sInicio de sesion (greetd/tuigreet) al FINAL%s\n" "$DIM" "$R"

# ---------- FIX 9: usuario y HOME reales (sudo seguro) ----------
REAL_USER="${SUDO_USER:-${USER:-$(id -un)}}"
[ -z "$REAL_USER" ] || [ "$REAL_USER" = "root" ] && REAL_USER="$(id -un 2>/dev/null)"
REAL_HOME="$(getent passwd "$REAL_USER" 2>/dev/null | cut -d: -f6)"
[ -z "$REAL_HOME" ] && REAL_HOME="/home/$REAL_USER"
info "Usuario destino: $REAL_USER   HOME: $REAL_HOME"

hdr "DETECCION DEL SISTEMA"
# ---------- Deteccion de distro y derivadas ----------
# DISTRO_DERIVADA: 0 = base, 1 = derivada admitida por su familia,
# 2 = derivada de otra familia no admitida, 3 = incompatible explícitamente.
# Arch y Artix no tienen una lista cerrada: un nombre nuevo se acepta cuando
# ID o ID_LIKE lo identifica como perteneciente a esas familias.
dwl_detect_distro(){
  _dd_id=${1:-unknown}
  _dd_like=${2:-}
  DISTRO_ID=$_dd_id
  DISTRO_LIKE=$_dd_like
  FAMILIA=unknown
  DISTRO_DERIVADA=2
  ARCH_NATIVE_CANDIDATE=0
  case "$_dd_id" in
    void) FAMILIA=void; DISTRO_DERIVADA=0 ;;
    arch|archlinux) FAMILIA=arch; DISTRO_DERIVADA=0 ;;
    fedora) FAMILIA=fedora; DISTRO_DERIVADA=0 ;;
    gentoo) FAMILIA=gentoo; DISTRO_DERIVADA=0 ;;
    devuan) FAMILIA=devuan; DISTRO_DERIVADA=0 ;;
    debian|ubuntu) FAMILIA=debian; DISTRO_DERIVADA=0 ;;
    artix) FAMILIA=artix; DISTRO_DERIVADA=0 ;;
    alpine) FAMILIA=alpine; DISTRO_DERIVADA=0 ;;
    slackware) FAMILIA=slackware; DISTRO_DERIVADA=0 ;;
    funtoo) FAMILIA="funtoo"; DISTRO_DERIVADA=3 ;;
    nobara) FAMILIA=fedora; DISTRO_DERIVADA=1 ;;
    linuxmint|pop|zorin|elementary|kali|raspbian|neon|mx|deepin|kubuntu|xubuntu|lubuntu|ubuntu-mate|ubuntu-budgie|ubuntustudio)
      FAMILIA=debian; DISTRO_DERIVADA=1 ;;
    *)
      # ID_LIKE es una lista de IDs separados por espacios. Hay que reconocer
      # esos IDs, no buscar "arch" dentro de cualquier nombre.
      _dd_like_spaced=" $_dd_like "
      case "$_dd_like_spaced" in
        *" artix "*) FAMILIA=artix; DISTRO_DERIVADA=1 ;;
        *" alpine "*) FAMILIA=alpine ;;
        *" slackware "*) FAMILIA=slackware ;;
        *" funtoo "*) FAMILIA=funtoo; DISTRO_DERIVADA=3 ;;
        *" arch "*) FAMILIA=arch; DISTRO_DERIVADA=1 ;;
        *" void "*) FAMILIA=void ;;
        *" gentoo "*) FAMILIA=gentoo ;;
        *" devuan "*) FAMILIA=devuan ;;
        *" debian "*|*" ubuntu "*) FAMILIA=debian ;;
        *" fedora "*) FAMILIA=fedora ;;
      esac
      # Un ID nuevo también puede llevar la marca como componente de su
      # nombre (my-arch, arch-linux, my-artix). No se acepta una coincidencia
      # parcial dentro de otra palabra, como "notarch".
      if [ "$FAMILIA" = "unknown" ]; then
        case "$_dd_id" in
          artix-*|*-artix|*-artix-*) FAMILIA=artix; DISTRO_DERIVADA=1 ;;
          arch-*|*-arch|*-arch-*) FAMILIA=arch; DISTRO_DERIVADA=1 ;;
        esac
      fi
      # Algunos derivados no completan ID_LIKE. arch-release, artix-release,
      # pacman.conf o la base local de pacman aportan una senal real; no basta
      # con tener el ejecutable pacman en una distribucion distinta.
      if [ "$FAMILIA" = "unknown" ]; then
        if [ -e "${DWL_ARTIX_RELEASE:-/etc/artix-release}" ]; then
          FAMILIA=artix; DISTRO_DERIVADA=1
        elif [ -e "${DWL_ARCH_RELEASE:-/etc/arch-release}" ] || \
             [ -f "${DWL_PACMAN_CONF:-/etc/pacman.conf}" ]; then
          FAMILIA=arch; DISTRO_DERIVADA=1
        else
          # La base local de pacman también sirve si falta pacman.conf. La
          # entrada filesystem es del sistema base, no de un paquete opcional.
          for _dd_pkg in "${DWL_PACMAN_DB:-/var/lib/pacman/local}"/filesystem-*; do
            if [ -d "$_dd_pkg" ]; then
              FAMILIA=arch; DISTRO_DERIVADA=1
              break
            fi
          done
        fi
      fi
      ;;
  esac
  # Toda derivada de Arch/Artix queda admitida por su familia, sin importar
  # si su nombre figura o no en documentación o en una lista previa.
  if [ "$FAMILIA" = "arch" ] || [ "$FAMILIA" = "artix" ]; then
    [ "$DISTRO_DERIVADA" = "0" ] || [ "$DISTRO_DERIVADA" = "3" ] || DISTRO_DERIVADA=1
  fi
}

# Comprueba requisitos antes de cualquier operación Privilegiada. Arch y Artix
# admiten cualquier derivada identificada; las demás familias conservan su
# reconocimiento explícito y las comprobaciones de paquetes e init.
dwl_check_distro_compatibility(){
  COMPAT_REASON=""
  if [ "$FAMILIA" = "unknown" ]; then
    COMPAT_REASON="No reconozco la distribucion ${DISTRO_ID:-unknown}. No se instalarán paquetes; usa Void, Arch, Fedora, Debian/Ubuntu, Gentoo, Devuan, Artix, Alpine o Slackware."
    return 1
  fi
  if [ "$FAMILIA" = "funtoo" ] || [ "${DISTRO_DERIVADA:-2}" = "3" ]; then
    case "${DISTRO_ID:-unknown} ${DISTRO_LIKE:-}" in
      *funtoo*) COMPAT_REASON="Funtoo no esta soportado: el proyecto esta archivado. Usa Gentoo Linux. No se instalarán paquetes." ;;
      *) COMPAT_REASON="La derivada ${DISTRO_ID:-unknown} no está soportada. No se instalarán paquetes." ;;
    esac
    return 1
  fi
  if [ "${DISTRO_DERIVADA:-2}" = "2" ] && [ "$FAMILIA" != "arch" ] && [ "$FAMILIA" != "artix" ]; then
    COMPAT_REASON="Detectamos ${DISTRO_ID:-unknown} como derivada de $FAMILIA, pero no está entre las derivadas comunes admitidas. Sus paquetes, repositorios o servicios pueden diferir. No se instalarán paquetes; usa la distribución base o reporta la derivada."
    return 1
  fi

  if [ "${DISTRO_ID:-}" = "mx" ] && [ ! -d "$DWL_SYSTEMD_DIR" ]; then
    COMPAT_REASON="MX Linux suele usar sysvinit; este instalador requiere systemd para la familia Debian. No se instalarán paquetes."
    return 1
  fi

  case "$FAMILIA" in
    arch|fedora|debian)
      if [ ! -d "$DWL_SYSTEMD_DIR" ]; then
        # Una derivada Arch puede usar OpenRC, runit, s6 o dinit (como
        # Artix). No la descartamos por systemd: se comprueba el init real
        # antes de sudo y solo se usa una ruta nativa positiva.
        if [ "$FAMILIA" = "arch" ] && [ "${DISTRO_DERIVADA:-2}" != "0" ]; then
          ARCH_NATIVE_CANDIDATE=1
        else
          COMPAT_REASON="Este instalador necesita systemd (${DISTRO_ID:-tu distro} usa la familia $FAMILIA y no lo tiene activo). No se instalarán paquetes; revisa el init de tu sistema."
          return 1
        fi
      fi
      ;;
  esac
  case "$FAMILIA" in
    arch|artix)
      if ! command -v pacman >/dev/null 2>&1; then
        COMPAT_REASON="Falta pacman en ${DISTRO_ID:-tu distro}. No se instalarán paquetes."
        return 1
      fi
      ;;
    alpine)
      if ! command -v apk >/dev/null 2>&1; then
        COMPAT_REASON="Falta apk en ${DISTRO_ID:-tu distro}. No se instalarán paquetes."
        return 1
      fi
      ;;
    slackware)
      if ! command -v installpkg >/dev/null 2>&1 && [ ! -x /sbin/installpkg ] && \
         ! command -v slackpkg >/dev/null 2>&1; then
        COMPAT_REASON="Faltan las herramientas de paquetes de Slackware (installpkg/slackpkg). No se instalarán paquetes."
        return 1
      fi
      ;;
    fedora)
      if ! command -v dnf >/dev/null 2>&1; then
        COMPAT_REASON="Falta dnf en ${DISTRO_ID:-tu distro}. No se instalarán paquetes."
        return 1
      fi
      ;;
    debian|devuan)
      if ! command -v apt-get >/dev/null 2>&1; then
        COMPAT_REASON="Falta apt-get en ${DISTRO_ID:-tu distro}. No se instalarán paquetes."
        return 1
      fi
      ;;
    void)
      if ! command -v xbps-install >/dev/null 2>&1; then
        COMPAT_REASON="Falta xbps-install en ${DISTRO_ID:-tu distro}. No se instalarán paquetes."
        return 1
      fi
      ;;
    gentoo)
      if ! command -v emerge >/dev/null 2>&1 || ! command -v portageq >/dev/null 2>&1; then
        COMPAT_REASON="Faltan emerge o portageq en ${DISTRO_ID:-tu distro}. No se instalarán paquetes."
        return 1
      fi
      ;;
  esac
  # Los sistemas inmutables no permiten estas escrituras ni cambios de init.
  # El prefijo permite probar el rechazo sin crear /run/ostree-booted.
  if [ -e "${DWL_OSTREE_BOOTED:-/run/ostree-booted}" ]; then
    COMPAT_REASON="Los sistemas inmutables (ostree) no estan soportados. No se instalarán paquetes."
    return 1
  fi
  return 0
}

ID=
ID_LIKE=
if [ -f "$DWL_OS_RELEASE" ]; then
  . "$DWL_OS_RELEASE"
fi
dwl_detect_distro "${ID:-unknown}" "${ID_LIKE:-}"
info "Distro detectada: $DISTRO_ID (familia: $FAMILIA)"
if ! dwl_check_distro_compatibility; then
  err "$COMPAT_REASON"
fi
if [ "$DISTRO_DERIVADA" = "1" ]; then
  warn "Derivada detectada: $DISTRO_ID. Se comprobarán el gestor de paquetes, el init y los repositorios de $FAMILIA; los nombres de paquetes y repositorios pueden variar."
fi

# Devuan puede tener varios init instalados a la vez. No basta con encontrar
# rc-update, runit o /etc/sv: hay que mirar el proceso real de PID 1. El nombre
# de /sbin/init también ayuda cuando el kernel lo muestra simplemente como init.
detect_devuan_init(){
  _dvi_proc=${DWL_DEVUAN_PROC:-/proc}
  _dvi_etc=${DWL_DEVUAN_ETC:-/etc}
  _dvi_run=${DWL_DEVUAN_RUN:-/run}
  _dvi_sbin=${DWL_DEVUAN_SBIN:-/sbin}
  _dvi_comm="$(cat "$_dvi_proc/1/comm" 2>/dev/null)"
  _dvi_cmd="$(cat "$_dvi_proc/1/cmdline" 2>/dev/null | tr '\0' ' ')"
  [ -n "$_dvi_cmd" ] || _dvi_cmd="$(ps -p 1 -o args= 2>/dev/null)"
  _dvi_target="$(readlink -f "$_dvi_sbin/init" 2>/dev/null)"
  _dvi_pid1="$_dvi_comm $_dvi_cmd"
  _dvi_argv0="$(printf '%s\n' "$_dvi_cmd" | awk '{print $1; exit}')"
  _dvi_argv0=${_dvi_argv0##*/}
  _dvi_target_name=${_dvi_target##*/}

  # Primero se clasifica el proceso real de PID 1. Los paquetes OpenRC/runit
  # instalados no son, por si solos, una senal de que esten activos. Se comparan
  # nombres completos: un argumento como /tmp/runit-test no es el init runit.
  case "$_dvi_comm" in
    systemd|systemd-init) INIT_SYS=systemd; return 0 ;;
    runsvdir|runit-init|runit) INIT_SYS=runit; return 0 ;;
    openrc-init|openrc) INIT_SYS=openrc; return 0 ;;
  esac
  case "$_dvi_argv0" in
    systemd|systemd-init) INIT_SYS=systemd; return 0 ;;
    runsvdir|runit-init|runit) INIT_SYS=runit; return 0 ;;
    openrc-init|openrc) INIT_SYS=openrc; return 0 ;;
  esac

  # /sbin/init ayuda cuando el kernel solo muestra "init". No se usa para
  # reetiquetar un PID 1 claramente diferente (por ejemplo, python). Una enlace
  # generico se deja para runtime, para no ocultar OpenRC con sysvinit.
  case "$_dvi_comm" in
    init|sysvinit|"")
      case "$_dvi_argv0" in
        init|sysvinit|"")
          case "$_dvi_target_name" in
            systemd|systemd-init) INIT_SYS=systemd; return 0 ;;
            runsvdir|runit-init|runit) INIT_SYS=runit; return 0 ;;
            openrc-init|openrc) INIT_SYS=openrc; return 0 ;;
          esac
          ;;
      esac
      ;;
  esac

  # Si /proc tiene una identidad de PID 1 pero no la reconocemos, no la
  # sustituimos por marcas de runtime: podrian ser restos de otro init. Un init
  # generico solo se admite si su destino también es sysvinit o init generico.
  if [ -n "$_dvi_comm" ]; then
    case "$_dvi_pid1" in
      "init init "*|"init /sbin/init "*|"init /usr/sbin/init "*|"init /bin/init "*|\
      "init /sbin/init"|"init /usr/sbin/init"|"init /bin/init")
        case "$_dvi_target" in
          *sysvinit*|""|"$_dvi_sbin/init"|"/usr/sbin/init"|"/sbin/init"|"/bin/init") ;;
          *) return 1 ;;
        esac
        ;;
      "sysvinit"|"sysvinit "*) ;;
      *) return 1 ;;
    esac
  fi

  # Una marca de systemd en runtime es motivo de rechazo, aunque PID 1 aparezca
  # como un init generico. No se continuara con un instalador que no lo soporta.
  if [ -d "$_dvi_run/systemd/system" ]; then
    INIT_SYS=systemd
    return 0
  fi

  # En Devuan OpenRC puede arrancar desde sysvinit como PID 1. /run/openrc es
  # un directorio de runtime, no el simple hecho de tener instalado rc-update.
  if [ -d "$_dvi_run/openrc" ] || [ -e "$_dvi_run/openrc/init" ]; then
    INIT_SYS=openrc
    return 0
  fi

  # Un PID 1 generico init/sysvinit ya identificado es sysvinit, aunque haya
  # un runsvdir funcionando como servicio. OpenRC ya se detecto arriba por su
  # marca de runtime porque puede arrancar desde sysvinit. No se acepta un
  # nombre arbitrario que solo contenga "init".
  case "$_dvi_pid1" in
    "sysvinit"|"sysvinit "*) INIT_SYS=sysvinit; return 0 ;;
    "init init "*|"init /sbin/init "*|"init /usr/sbin/init "*|"init /bin/init "*|\
    "init /sbin/init"|"init /usr/sbin/init"|"init /bin/init")
      case "$_dvi_target" in
        *sysvinit*|""|"$_dvi_sbin/init"|"/usr/sbin/init"|"/sbin/init"|"/bin/init")
          INIT_SYS=sysvinit; return 0 ;;
        *) return 1 ;;
      esac
      ;;
  esac

  # Solo cuando PID 1 es generico o no hay datos de /proc, otros procesos
  # pueden revelar que OpenRC o runit esta activo.
  _dvi_active="$(ps -eo comm= 2>/dev/null | awk '
    $1 == "runsvdir" || $1 == "runit-init" { print "runit"; exit }
    $1 == "openrc-init" || $1 == "openrc" { print "openrc"; exit }
  ')"
  if [ -n "$_dvi_active" ]; then INIT_SYS="$_dvi_active"; return 0; fi

  if [ -d "$_dvi_run/runit" ] || [ -d "$_dvi_run/runit/supervise" ]; then
    INIT_SYS=runit
    return 0
  fi

  # Sin /proc no se debe adivinar a partir de paquetes instalados. Solo se
  # aceptan senales positivas de runtime o el init SysV por defecto.
  if [ -z "${_dvi_comm}${_dvi_cmd}" ]; then
    if command -v sv >/dev/null 2>&1 && [ -L "$_dvi_etc/service" ]; then
      INIT_SYS=runit
      return 0
    fi
    if [ -x "$_dvi_sbin/init" ] || [ -d "$_dvi_etc/init.d" ]; then
      INIT_SYS=sysvinit
      return 0
    fi
  fi
  return 1
}

# Detectar el init de Artix, Alpine y Slackware sin confundirlo con los
# paquetes de init instalados. Artix puede tener varios supervisores a la vez;
# por eso se prioriza la identidad real de PID 1 y solo despues se miran las
# marcas de runtime. s6 y dinit no se tratan como runit/OpenRC.
detect_native_init(){
  _dni_proc=${DWL_NATIVE_PROC:-/proc}
  _dni_etc=${DWL_NATIVE_ETC:-/etc}
  _dni_run=${DWL_NATIVE_RUN:-/run}
  _dni_sbin=${DWL_NATIVE_SBIN:-/sbin}
  _dni_comm="$(cat "$_dni_proc/1/comm" 2>/dev/null)"
  _dni_cmd="$(cat "$_dni_proc/1/cmdline" 2>/dev/null | tr '\0' ' ')"
  [ -n "$_dni_cmd" ] || _dni_cmd="$(ps -p 1 -o args= 2>/dev/null)"
  _dni_argv0="$(printf '%s\n' "$_dni_cmd" | awk '{print $1; exit}')"
  _dni_argv0=${_dni_argv0##*/}
  _dni_target="$(readlink -f "$_dni_sbin/init" 2>/dev/null)"
  _dni_target_name=${_dni_target##*/}

  # Un PID 1 reconocible manda sobre cualquier directorio residual de otro init.
  case "$_dni_comm" in
    systemd|systemd-init) INIT_SYS=systemd; return 0 ;;
    openrc-init|openrc) INIT_SYS=openrc; return 0 ;;
    runsvdir|runit-init|runit) INIT_SYS=runit; return 0 ;;
    s6-svscan|s6-linux-init|s6-init) INIT_SYS=s6; return 0 ;;
    dinit|dinit-init) INIT_SYS=dinit; return 0 ;;
  esac
  case "$_dni_argv0" in
    systemd|systemd-init) INIT_SYS=systemd; return 0 ;;
    openrc-init|openrc) INIT_SYS=openrc; return 0 ;;
    runsvdir|runit-init|runit) INIT_SYS=runit; return 0 ;;
    s6-svscan|s6-linux-init|s6-init) INIT_SYS=s6; return 0 ;;
    dinit|dinit-init) INIT_SYS=dinit; return 0 ;;
  esac
  # No se reetiqueta un PID 1 desconocido (python, un wrapper, etc.) a partir
  # de directorios que pueden pertenecer a otro init.
  case "$_dni_comm" in
    ""|init|sysvinit) ;;
    *) return 1 ;;
  esac
  case "$_dni_argv0" in
    ""|init|sysvinit) ;;
    *) return 1 ;;
  esac

  # El enlace de init solo es una senal auxiliar cuando PID 1 es generico o no
  # hay datos. Un PID 1 desconocido ya fue rechazado arriba.
  case "$_dni_target_name" in
    systemd|systemd-init) INIT_SYS=systemd; return 0 ;;
    openrc-init|openrc) INIT_SYS=openrc; return 0 ;;
    runsvdir|runit-init|runit) INIT_SYS=runit; return 0 ;;
    s6-svscan|s6-linux-init|s6-init) INIT_SYS=s6; return 0 ;;
    dinit|dinit-init) INIT_SYS=dinit; return 0 ;;
  esac

  # systemd activo es un motivo de rechazo, no una señal para elegir OpenRC.
  if [ -d "$DWL_SYSTEMD_DIR" ] || [ -d "$_dni_run/systemd/system" ]; then
    INIT_SYS=systemd
    return 0
  fi
  # En Slackware, un PID 1 generico junto a inittab y rc.d es una identidad
  # positiva del propio init; no se confunde con runit instalado como extra.
  if [ "$FAMILIA" = "slackware" ] && [ -d "$_dni_etc/rc.d" ] && [ -f "$_dni_etc/inittab" ]; then
    case "$_dni_comm:$_dni_argv0" in
      :|init:init|init:sysvinit|sysvinit:init|sysvinit:sysvinit)
        INIT_SYS=slackware
        return 0
        ;;
    esac
  fi
  if [ -d "$_dni_run/openrc" ] || [ -e "$_dni_run/openrc/init" ]; then
    INIT_SYS=openrc
    return 0
  fi
  if [ -d "$_dni_run/runit/service" ] || [ -d "$_dni_run/runit/supervise" ]; then
    INIT_SYS=runit
    return 0
  fi
  if [ -d "$_dni_run/s6" ] || [ -d "$_dni_run/s6-rc" ] || \
     { [ -d "$_dni_run/service" ] && [ -d "$_dni_etc/s6/current" ]; }; then
    INIT_SYS=s6
    return 0
  fi
  if [ -d "$_dni_run/dinit" ] || [ -e "$_dni_run/dinit.pid" ]; then
    INIT_SYS=dinit
    return 0
  fi

  # Sin /proc, ps puede revelar el supervisor real. Se comparan nombres
  # completos para no confundir un argumento como /tmp/runit-test con runit.
  _dni_active="$(ps -eo comm= 2>/dev/null | awk '
    $1 == "runsvdir" || $1 == "runit-init" { print "runit"; exit }
    $1 == "openrc-init" || $1 == "openrc" { print "openrc"; exit }
    $1 == "s6-svscan" || $1 == "s6-linux-init" { print "s6"; exit }
    $1 == "dinit" || $1 == "dinit-init" { print "dinit"; exit }
  ')"
  if [ -n "$_dni_active" ]; then INIT_SYS="$_dni_active"; return 0; fi

  # Sin datos de PID 1, Alpine solo ofrece OpenRC y Slackware solo ofrece sus
  # scripts rc.d. En Artix no se adivina: hace falta una señal positiva.
  if [ -z "${_dni_comm}${_dni_cmd}" ]; then
    case "$FAMILIA" in
      alpine)
        if command -v rc-update >/dev/null 2>&1 && [ -d "$_dni_etc/init.d" ]; then
          INIT_SYS=openrc
          return 0
        fi
        ;;
      slackware)
        if [ -d "$_dni_etc/rc.d" ] && [ -f "$_dni_etc/inittab" ]; then
          INIT_SYS=slackware
          return 0
        fi
        ;;
    esac
  fi

  return 1
}

# Detectar el init REAL para el bloque final de greetd. Void siempre usa
# runit; Gentoo distingue OpenRC/systemd; Devuan distingue los tres init.
if [ "$FAMILIA" = "void" ]; then INIT_SYS=runit
elif [ "$FAMILIA" = "devuan" ]; then
  detect_devuan_init || err "No se pudo identificar sysvinit, OpenRC o runit en Devuan. No se configurara el inicio de sesion."
  [ "$INIT_SYS" != "systemd" ] || err "Devuan se ejecuta con systemd, que no es compatible con este instalador."
elif [ "$FAMILIA" = "arch" ] && [ "${ARCH_NATIVE_CANDIDATE:-0}" = "1" ]; then
  # Una derivada Arch sin systemd solo avanza si PID 1 o sus directorios
  # identifican un init nativo. Así no se convierte un Arch incompleto en
  # Artix por el simple hecho de no tener /run/systemd/system.
  detect_native_init || err "Este instalador necesita systemd o un init nativo reconocido (OpenRC, runit, s6 o dinit) en ${DISTRO_ID:-tu distro}. No se instalaran paquetes."
  case "$INIT_SYS" in
    openrc|runit|s6|dinit)
      info "Derivada Arch detectada con init nativo $INIT_SYS; se usara el camino de Artix"
      FAMILIA=artix
      ;;
    systemd)
      err "${DISTRO_ID:-Tu distro} se ejecuta con systemd, pero no se detecto su directorio de runtime. No se instalaran paquetes."
      ;;
    *)
      err "Init ${INIT_SYS:-desconocido} no compatible con ${DISTRO_ID:-tu distro}. No se instalaran paquetes."
      ;;
  esac
elif [ "$FAMILIA" = "artix" ] || [ "$FAMILIA" = "alpine" ] || [ "$FAMILIA" = "slackware" ]; then
  detect_native_init || err "No se pudo identificar el init nativo de ${DISTRO_ID:-tu distro}. No se instalaran paquetes ni se cambiara el init."
  [ "$INIT_SYS" != "systemd" ] || err "${DISTRO_ID:-Tu distro} se ejecuta con systemd; este instalador no cambia ese init."
  case "$FAMILIA:$INIT_SYS" in
    artix:openrc|artix:runit|artix:s6|artix:dinit|alpine:openrc|slackware:slackware) ;;
    *) err "Init ${INIT_SYS:-desconocido} no compatible con ${DISTRO_ID:-tu distro}. No se instalaran paquetes." ;;
  esac
elif [ -d "$DWL_SYSTEMD_DIR" ]; then INIT_SYS=systemd
elif command -v rc-update >/dev/null 2>&1 || [ -x /sbin/rc-update ] || [ -x /usr/sbin/rc-update ]; then INIT_SYS=openrc
else
  err "No detecte un init compatible (${ID:-tu distro}). No se puede configurar el inicio de sesion."
fi
info "Init detectado: $INIT_SYS"

# ---------- FIX 12: credencial sudo viva todo el rato ----------
# Se pide sudo solo después de validar distro, derivadas e init. Una derivada
# incompatible termina aquí sin privilegios ni actualizaciones de paquetes.
sudo -v || err "Necesitas privilegios de sudo para continuar."
( while :; do sudo -v; sleep 60; done ) >/dev/null 2>&1 &
SUDO_KEEPALIVE=$!
trap 'kill "$SUDO_KEEPALIVE" 2>/dev/null' EXIT
trap 'kill "$SUDO_KEEPALIVE" 2>/dev/null; exit 130' INT TERM
ok "Credencial sudo cacheada (se renueva sola durante la compilacion)"

# Detectar la sesion antes de configurar servicios: en runit, una sesion
# abierta obliga a diferir tanto greetd como los servicios base.
ON_TTY1=0
CUR_TTY="$(tty 2>/dev/null || true)"
case "$CUR_TTY" in */tty1) ON_TTY1=1 ;; esac
IN_SESSION=0
if [ -n "${WAYLAND_DISPLAY:-}" ] || [ -n "${DISPLAY:-}" ] || [ -n "${XDG_SESSION_ID:-}" ] || \
   [ -n "${XDG_SESSION_TYPE:-}" ] || [ -n "${DESKTOP_SESSION:-}" ] || \
   [ -n "${XDG_CURRENT_DESKTOP:-}" ] || [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
  IN_SESSION=1
fi
# Al ejecutar desde otra tty no heredamos necesariamente DISPLAY. Un gestor o un
# compositor activo es una senal conservadora de sesion abierta: diferimos en
# lugar de arriesgar matar la sesion de otra terminal.
if [ "$IN_SESSION" -eq 0 ]; then
  if ps -eo comm= 2>/dev/null | awk '
    $1 == "greetd" || $1 == "lightdm" || $1 == "gdm" || $1 == "gdm3" ||
    $1 == "sddm" || $1 == "Xorg" || $1 == "Xwayland" || $1 == "weston" ||
    $1 == "sway" || $1 == "dwl" || $1 == "wayfire" || $1 == "hyprland" ||
    $1 == "gnome-shell" || $1 == "plasmashell" || $1 == "cinnamon" ||
    $1 == "xfce4-session" || $1 == "lxsession" || $1 == "lxqt-session" ||
    $1 == "mate-session" || $1 == "kwin_wayland" || $1 == "mutter" { found=1 }
    END { exit !found }
  '; then
    IN_SESSION=1
  fi
fi
[ "$ON_TTY1" -eq 1 ] && IN_SESSION=1
DEFERRED=0
GREETD_BOOT_ONLY=0
DEV_UAN_DEFERRED_SERVICES=""
DEV_UAN_DEFERRED_DISABLE=""

# ---------- wlroots: se busca en los repos de CADA distro ----------
# dwl necesita la serie wlroots 0.20 (wlroots-0.20). En cada distro se busca
# primero la 0.20.x mas reciente de sus repos (wlr_repo_check). Si no existe,
# se compila la 0.20.x mas reciente desde fuente (build_wlroots_fuente).
# Nunca se fija una version para una distro concreta.
WLR_SERIE="0.20"
WLR_MODO=""          # repo = viene de los repos de la distro; fuente = se compila
WLR_REPO_VER=""
WLR_PKG=""           # Nombre exacto del paquete seleccionado en el repositorio
WLR_PC=""
WLR_VERSION=""

# Solo se acepta el pkg-config de la serie fijada por el commit de dwl. El
# nombre generico y las series anteriores o posteriores no son interchangeables.
check_wlr_pc(){
  _cwp_pc="wlroots-$WLR_SERIE"
  WLR_PC="$_cwp_pc"
  WLR_VERSION=""
  pkg-config --exists "$_cwp_pc" 2>/dev/null || return 1
  WLR_VERSION=$(pkg-config --modversion "$_cwp_pc" 2>/dev/null) || return 1
  case "$WLR_VERSION" in
    "$WLR_SERIE"|"$WLR_SERIE".*) return 0 ;;
  esac
  return 1
}

wlr_repo_check(){
  WLR_REPO_VER=""
  WLR_PKG=""
  case "$FAMILIA" in
    debian|devuan) WLR_REPO_VER="$(apt-cache policy "libwlroots-$WLR_SERIE-dev" 2>/dev/null | awk '/Candidat|Candidate/{print $2; exit}')" ;;
    fedora) WLR_REPO_VER="$(dnf list --available wlroots-devel 2>/dev/null | awk '/^wlroots-devel\./{print $2; exit}')" ;;
    arch|artix) WLR_REPO_VER="$(pacman -Si "wlroots$WLR_SERIE" 2>/dev/null | awk -F': *' '{key=$1; gsub(/[[:space:]]/,"",key); if(tolower(key)=="version"){print $2; exit}}')" ;;
    alpine)
      # Alpine renombro los paquetes al introducir varias series: v3.24/edge
      # usan wlroots0.20-dev; versiones anteriores usan wlroots-dev. En este
      # ultimo caso comprobamos la version para no aceptar 0.19 como 0.20.
      for _alpine_wlr_pkg in "wlroots$WLR_SERIE-dev" wlroots-dev; do
        _alpine_wlr_ver="$(apk policy "$_alpine_wlr_pkg" 2>/dev/null | awk -F: -v series="$WLR_SERIE." '
          {
            v=$1
            gsub(/[[:space:]]/, "", v)
            if (v == "V") { v=$2; gsub(/[[:space:]]/, "", v) }
            if (index(v, series) == 1) { print v; exit }
          }
        ')"
        if [ -z "$_alpine_wlr_ver" ]; then
          _alpine_wlr_ver="$(apk search -e -q -v "$_alpine_wlr_pkg" 2>/dev/null | awk -v pkg="$_alpine_wlr_pkg" -v series="$WLR_SERIE." '
            index($0, pkg "-") == 1 {
              v=substr($0, length(pkg)+2)
              if (index(v, series) == 1) { print v; exit }
            }
          ')"
        fi
        case "$_alpine_wlr_ver" in
          "$WLR_SERIE".*)
            WLR_REPO_VER="$_alpine_wlr_ver"
            WLR_PKG="$_alpine_wlr_pkg"
            return 0
            ;;
        esac
      done
      ;;
    void)   WLR_REPO_VER="$(xbps-query -R "wlroots$WLR_SERIE-devel" -p pkgver 2>/dev/null | sed "s/^wlroots$WLR_SERIE-devel-//")" ;;
    # Portage usa SLOTs: gui-libs/wlroots:0.20 (no "wlroots0.20").
    gentoo) WLR_REPO_VER="$(portageq best_visible / "gui-libs/wlroots:$WLR_SERIE" 2>/dev/null | sed -e 's/:.*//' -e 's|.*/||' -e 's/^wlroots-//' -e 's/-r[0-9][0-9]*$//')" ;;
  esac
  case "$WLR_REPO_VER" in
    "$WLR_SERIE".*) return 0 ;;
  esac
  WLR_REPO_VER=""
  WLR_PKG=""
  return 1
}
# Ultima 0.20.x publicada en el repositorio upstream (tags de wlroots).
# Si no hay red, se usa 0.20.2 (la ultima comprobada).
wlr_ultima_tag(){
  _t="$(git ls-remote --tags --refs https://gitlab.freedesktop.org/wlroots/wlroots.git 2>/dev/null \
        | sed -n "s|.*refs/tags/\(${WLR_SERIE}\.[0-9][0-9]*\)\$|\1|p" | sort -V | tail -n1)"
  printf '%s' "${_t:-0.20.2}"
}
if [ "$FAMILIA" = "debian" ] || [ "$FAMILIA" = "devuan" ]; then
  [ "$FAMILIA" = "devuan" ] || [ -d "$DWL_SYSTEMD_DIR" ] || err "Este instalador necesita systemd (tu sistema no lo usa)."
  info "Actualizando indice de APT..."
  sudo apt-get $APT_LOCK update -qq >/dev/null 2>&1 || warn "apt-get update reporto errores (revisa la red)"
elif [ "$FAMILIA" = "gentoo" ]; then
  command -v emerge >/dev/null 2>&1 || err "Falta emerge: instala Portage antes de ejecutar el instalador."
  command -v portageq >/dev/null 2>&1 || err "Falta portageq: tu instalacion de Portage esta incompleta."
  info "Sincronizando los repositorios de Portage..."
  sudo emerge --sync >/dev/null 2>&1 || warn "emerge --sync reporto errores; se usara el indice ya existente"
fi

# ---------- Espacio libre ----------
FREE_GB="$(df -BG --output=avail / 2>/dev/null | tail -n1 | tr -dc '0-9')"
if [ -n "$FREE_GB" ] && [ "$FREE_GB" -lt 20 ]; then
  warn "Solo quedan ${FREE_GB} GB libres en / (se recomiendan 20 GB)."
  confirm "Continuar igualmente?" || err "Cancelado. Libera espacio y vuelve a intentarlo."
else
  ok "Espacio libre: ${FREE_GB:-desconocido} GB"
fi

hdr "CONFIGURACION"
# ---------- Teclado ----------
echo
printf "  %sSelecciona distribucion de teclado:%s\n" "$B" "$R"
printf "    %s1%s) us    %s2%s) es    %s3%s) latam\n" "$CYAN" "$R" "$CYAN" "$R" "$CYAN" "$R"
printf "  %sOpcion [3]:%s " "$CYAN" "$R"; read -r KB; KB="${KB:-3}"
case "$KB" in
  1) KB_LAYOUT="us"; KB_CONSOLE="us" ;;
  2) KB_LAYOUT="es"; KB_CONSOLE="es" ;;
  *) KB_LAYOUT="latam"; KB_CONSOLE="la-latin1" ;;
esac
ok "Teclado seleccionado: $KB_LAYOUT"

# ---------- Zona horaria ----------
echo
printf "  %s[?]%s Pais (ejemplo: Mexico, Paraguay, Bolivia, etc.) %s[vacio = America/Bogota]%s: " "$CYAN" "$R" "$GREY" "$R"; read -r TZIN
TZIN="${TZIN:-America/Bogota}"
resolv_tz(){
  case "$(printf '%s' "$1" | tr -d ' ')" in
    [Cc]olombia)                              echo "America/Bogota" ;;
    [Mm]exico|[Mm]éxico)                      echo "America/Mexico_City" ;;
    [Aa]rgentina)                             echo "America/Buenos_Aires" ;;
    [Ee]spana|[Ee]spaña|[Ss]pain)             echo "Europe/Madrid" ;;
    [Cc]hile)                                 echo "America/Santiago" ;;
    [Pp]eru|[Pp]erú)                          echo "America/Lima" ;;
    [Ee]cuador)                               echo "America/Guayaquil" ;;
    [Vv]enezuela)                             echo "America/Caracas" ;;
    [Uu]ruguay)                               echo "America/Montevideo" ;;
    [Bb]olivia)                               echo "America/La_Paz" ;;
    [Pp]araguay)                              echo "America/Asuncion" ;;
    [Gg]uatemala)                             echo "America/Guatemala" ;;
    [Cc]uba)                                  echo "America/Havana" ;;
    [Cc]osta[Rr]ica)                          echo "America/Costa_Rica" ;;
    [Pp]anama|[Pp]anamá)                      echo "America/Panama" ;;
    [Rr]epublica[Dd]ominicana)                echo "America/Santo_Domingo" ;;
    [Ee]stados[Uu]nidos|[Uu][Ss][Aa])         echo "America/New_York" ;;
    *)  # o lo busca tal cual en el arbol zoneinfo
        if [ -f "/usr/share/zoneinfo/$1" ]; then echo "$1"
        else find /usr/share/zoneinfo -type f 2>/dev/null | grep -i "/$1\$" | head -n1 | sed 's|.*/zoneinfo/||'; fi ;;
  esac
}
TZONE="$(resolv_tz "$TZIN")"
if [ -n "$TZONE" ] && [ -f "/usr/share/zoneinfo/$TZONE" ]; then
  sudo ln -sf "/usr/share/zoneinfo/$TZONE" /etc/localtime
  if [ "$FAMILIA" = "void" ]; then
    if grep -q '^TIMEZONE=' /etc/rc.conf 2>/dev/null; then
      sudo sed -i "s|^TIMEZONE=.*|TIMEZONE=\"$TZONE\"|" /etc/rc.conf
    else
      echo "TIMEZONE=\"$TZONE\"" | sudo tee -a /etc/rc.conf >/dev/null
    fi
    [ -d /etc/sv/chronyd ] && { sudo ln -sfn /etc/sv/chronyd /var/service/; sudo sv start chronyd >/dev/null 2>&1; }
  elif [ "$FAMILIA" = "devuan" ]; then
    # Debian/Devuan guardan la zona en /etc/timezone y /etc/localtime.
    # El servicio chrony se habilita despues de instalar los paquetes.
    printf '%s\n' "$TZONE" | sudo tee /etc/timezone >/dev/null
  elif [ "$FAMILIA" = "artix" ] || [ "$FAMILIA" = "alpine" ] || [ "$FAMILIA" = "slackware" ]; then
    # Estos init no usan timedatectl. Solo guardamos la zona aqui; los servicios
    # se habilitan y arrancan despues de instalar paquetes y evaluar la sesion.
    printf '%s\n' "$TZONE" | sudo tee /etc/timezone >/dev/null
  elif [ "$INIT_SYS" = "openrc" ]; then
    # OpenRC lee /etc/localtime y /etc/timezone; timedatectl/systemctl no existen.
    printf '%s\n' "$TZONE" | sudo tee /etc/timezone >/dev/null
    if [ -f /etc/init.d/chronyd ]; then
      sudo rc-update add chronyd default >/dev/null 2>&1 || true
      sudo rc-service chronyd restart >/dev/null 2>&1 || true
    fi
  else
    sudo timedatectl set-timezone "$TZONE" 2>/dev/null || true
    sudo systemctl enable --now chronyd.service >/dev/null 2>&1 || sudo systemctl enable --now chrony.service >/dev/null 2>&1 || true
  fi
  ok "Zona horaria: $TZONE"
else
  warn "No encontre la zona '$TZIN'; se deja la que ya tenias"
fi

# Componentes opcionales: preguntar primero por su instalacion. Enter/s
# instala; n omite. Las opciones de linea de comando o variables evitan la
# pregunta y conservan la omision solicitada.
if [ "$DWL_SKIP_FIREFOX" != "1" ] && ! confirm_install "Instalar Firefox?"; then
  DWL_SKIP_FIREFOX=1
  info "Firefox omitido; Super+B usara otro navegador disponible y un Firefox ya instalado se conserva"
fi
if [ "$DWL_SKIP_NERD_FONTS" != "1" ] && ! confirm_install "Instalar Nerd Fonts? Sin ella, la barra y la terminal se veran peor esteticamente"; then
  DWL_SKIP_NERD_FONTS=1
fi
if [ "$DWL_SKIP_NERD_FONTS" = "1" ]; then
  warn "Nerd Fonts omitida: sin sus iconos, la barra y la terminal se veran peor esteticamente; usaran una fuente de respaldo"
fi

# Un paquete es "disponible" si tiene candidato instalable. Ojo: apt-cache show puede
# mostrar un paquete sin candidato (firefox-esr en Mint); eso no es disponible.
apt_disponible(){
  _c="$(apt-cache policy "$1" 2>/dev/null | awk '/Candidat|Candidate/{print $2; exit}')"
  [ -n "$_c" ] && [ "$_c" != "(ninguno)" ] && [ "$_c" != "(none)" ]
}

# En Devuan greetd incluye agreety. Si tuigreet no tiene candidato, todavía
# podemos intentar greetd + agreety; en las demas distros se conserva el
# comportamiento previo de no configurar greetd sin tuigreet.
greeter_repo_available(){
  apt_disponible tuigreet && return 0
  [ "$FAMILIA" = "devuan" ] || return 1
  apt_disponible greetd
}

# ---------- Init nativos: Artix, Alpine y Slackware ----------
# Estas funciones no son los helpers devuan_*: Artix tiene sus propios
# directorios y comandos para OpenRC, runit, s6 y dinit; Alpine usa OpenRC y
# Slackware usa scripts executables en /etc/rc.d. Ninguna función instala un
# init nuevo ni cambia /sbin/init.

native_command(){
  _nc_name=$1
  command -v "$_nc_name" 2>/dev/null && return 0
  for _nc_dir in "$DWL_NATIVE_LOCAL/bin" "$DWL_NATIVE_LOCAL/sbin" "$DWL_NATIVE_USR/bin" "$DWL_NATIVE_USR/sbin" "$DWL_NATIVE_USR/lib/elogind" "$DWL_NATIVE_USR/lib64/elogind" "$DWL_NATIVE_USR/libexec" "${DWL_NATIVE_LIB:-/lib}/elogind" "${DWL_NATIVE_LIB64:-/lib64}/elogind" "$DWL_NATIVE_SBIN" /usr/local/bin /usr/local/sbin /usr/lib/elogind /usr/lib64/elogind /usr/libexec /bin /usr/bin /usr/sbin /sbin; do
    if [ -x "$_nc_dir/$_nc_name" ]; then
      printf '%s\n' "$_nc_dir/$_nc_name"
      return 0
    fi
  done
  return 1
}

native_runit_source_dir(){
  _nrs_name=$1
  if [ -d "$DWL_NATIVE_ETC/runit/sv/$_nrs_name" ]; then
    printf '%s\n' "$DWL_NATIVE_ETC/runit/sv/$_nrs_name"
  elif [ -d "$DWL_NATIVE_ETC/sv/$_nrs_name" ]; then
    printf '%s\n' "$DWL_NATIVE_ETC/sv/$_nrs_name"
  else
    return 1
  fi
}

# Artix seatd-runit/elogind-runit exponen el daemon como sv/logind. Reutiliza
# ese alias en vez de crear una segunda entrada de supervicion para seatd.
native_runit_boot_target(){
  _nrbt_name=$1
  _nrbt_source="$(native_runit_source_dir "$_nrbt_name" 2>/dev/null)" || return 1
  case "$_nrbt_name" in
    seatd|elogind)
      _nrbt_alias="$(native_runit_source_dir logind 2>/dev/null)" || _nrbt_alias=""
      if [ -n "$_nrbt_alias" ]; then
        _nrbt_source_real="$(readlink -f "$_nrbt_source" 2>/dev/null)"
        _nrbt_alias_real="$(readlink -f "$_nrbt_alias" 2>/dev/null)"
        if [ -n "$_nrbt_source_real" ] && [ "$_nrbt_source_real" = "$_nrbt_alias_real" ]; then
          printf '%s\n' logind
          return 0
        fi
      fi
      ;;
  esac
  printf '%s\n' "$_nrbt_name"
}

native_runit_active_dir(){
  for _nra_dir in "$DWL_NATIVE_RUN/runit/service" "$DWL_NATIVE_VAR/service" "$DWL_NATIVE_ETC/service" /service; do
    if [ -d "$_nra_dir" ] || [ -L "$_nra_dir" ]; then
      printf '%s\n' "$_nra_dir"
      return 0
    fi
  done
  return 1
}

native_s6_native_exists(){
  _nsn_name=$1
  [ -f "$DWL_NATIVE_ETC/s6/sv/$_nsn_name/type" ] || \
  [ -f "$DWL_NATIVE_ETC/s6/adminsv/$_nsn_name/type" ] || \
  [ -f "$DWL_NATIVE_ETC/s6/sv/$_nsn_name-srv/type" ] || \
  [ -f "$DWL_NATIVE_ETC/s6/adminsv/$_nsn_name-srv/type" ] || {
    # Algunos paquetes Artix publican un bundle con otro nombre (por ejemplo,
    # seatd-s6 entrega logind/contents.d/seatd-srv). No crear otro servicio.
    for _nsn_dir in "$DWL_NATIVE_ETC/s6/sv/"* "$DWL_NATIVE_ETC/s6/adminsv/"*; do
      [ -f "$_nsn_dir/type" ] || continue
      [ "$(cat "$_nsn_dir/type" 2>/dev/null)" = "bundle" ] || continue
      if [ -e "$_nsn_dir/contents.d/$_nsn_name" ] || \
         [ -e "$_nsn_dir/contents.d/$_nsn_name-srv" ]; then
        return 0
      fi
    done
    return 1
  }
}

# Nombre del bundle que debe habilitarse para un servicio. Si el paquete ya
# tiene un bundle, se conserva su nombre; si solo hay NAME-srv/NAME-log se
# crea el bundle NAME que la documentacion de Artix espera.
native_s6_boot_target(){
  _nsbt_name=$1
  for _nsbt_dir in "$DWL_NATIVE_ETC/s6/sv/"* "$DWL_NATIVE_ETC/s6/adminsv/"*; do
    [ -f "$_nsbt_dir/type" ] || continue
    [ "$(cat "$_nsbt_dir/type" 2>/dev/null)" = "bundle" ] || continue
    if [ -e "$_nsbt_dir/contents.d/$_nsbt_name" ] || \
       [ -e "$_nsbt_dir/contents.d/$_nsbt_name-srv" ]; then
      printf '%s\n' "${_nsbt_dir##*/}"
      return 0
    fi
  done
  if [ -f "$DWL_NATIVE_ETC/s6/sv/$_nsbt_name/type" ] || \
     [ -f "$DWL_NATIVE_ETC/s6/adminsv/$_nsbt_name/type" ]; then
    printf '%s\n' "$_nsbt_name"
    return 0
  fi
  return 1
}

# Nombre del script rc.d real para un servicio logico. Slackware usa
# rc.messagebus para D-Bus y rc.chrony para chrony en los paquetes que los
# incluyen; ademas hay instalaciones locales con nombres alternativos.
slackware_rc_name(){
  _swrn_name=$1
  case "$_swrn_name" in
    dbus)
      if [ -f "$DWL_NATIVE_ETC/rc.d/rc.messagebus" ]; then
        printf '%s\n' messagebus
      elif [ -f "$DWL_NATIVE_ETC/rc.d/rc.dbus" ]; then
        printf '%s\n' dbus
      else
        printf '%s\n' messagebus
      fi
      ;;
    chrony|chronyd)
      if [ -f "$DWL_NATIVE_ETC/rc.d/rc.chrony" ]; then
        printf '%s\n' chrony
      elif [ -f "$DWL_NATIVE_ETC/rc.d/rc.chronyd" ]; then
        printf '%s\n' chronyd
      else
        printf '%s\n' chrony
      fi
      ;;
    *) printf '%s\n' "$_swrn_name" ;;
  esac
}

# Comprueba si un script rc.d declara una accion. No asumimos que todos los
# scripts Slackware implementan start/stop/status: algunos solo se ejecutan al
# arrancar. Devolver fallo es preferible a informar un estado falso.
slackware_rc_has_action(){
  _swrha_file=$1
  _swrha_action=$2
  [ -f "$_swrha_file" ] || return 1
  grep -Eq "(^|[[:space:];|])${_swrha_action}[[:space:]]*([)]|\\|)|^${_swrha_action}[[:space:]]*\\(\\)[[:space:]]*\\{" "$_swrha_file" 2>/dev/null
}

native_dinit_definition(){
  _ndd_name=$1
  for _ndd_dir in "$DWL_NATIVE_ETC/dinit.d" "$DWL_NATIVE_USR/lib/dinit.d" /usr/lib/dinit.d; do
    if [ -f "$_ndd_dir/$_ndd_name" ]; then
      printf '%s\n' "$_ndd_dir/$_ndd_name"
      return 0
    fi
  done
  return 1
}

# seatd-dinit y elogind-dinit declaran logind como bundle interno que depende
# del daemon. Habilitar logind conserva esa relacion en lugar de crear una
# activacion independiente del daemon.
native_dinit_boot_target(){
  _ndbt_name=$1
  case "$_ndbt_name" in
    seatd|elogind)
      _ndbt_logind="$(native_dinit_definition logind 2>/dev/null)" || _ndbt_logind=""
      if [ -n "$_ndbt_logind" ] && native_dinit_definition "$_ndbt_name" >/dev/null 2>&1 && \
         grep -Eq "^[[:space:]]*depends-on[[:space:]]*=[[:space:]]*$_ndbt_name([[:space:]]|$)" "$_ndbt_logind" 2>/dev/null; then
        printf '%s\n' logind
        return 0
      fi
      ;;
  esac
  printf '%s\n' "$_ndbt_name"
}

native_service_exists(){
  _nse_name=$1
  case "$INIT_SYS" in
    openrc) [ -f "$DWL_NATIVE_ETC/init.d/$_nse_name" ] ;;
    runit) native_runit_source_dir "$_nse_name" >/dev/null 2>&1 ;;
    s6) native_s6_native_exists "$_nse_name" ;;
    dinit) native_dinit_definition "$_nse_name" >/dev/null 2>&1 ;;
    slackware)
      if [ "$_nse_name" = "greetd" ]; then
        # rc.greetd es un script de control heredado, no el arranque SBo en
        # runlevel 4. Solo rc.4.greetd o un hook rc.4.local lo representan.
        [ -f "$DWL_NATIVE_ETC/rc.d/rc.4.greetd" ] || \
        { [ -f "$DWL_NATIVE_ETC/rc.d/rc.4.local" ] && \
          grep -q 'greetd' "$DWL_NATIVE_ETC/rc.d/rc.4.local" 2>/dev/null; }
        return
      fi
      _nse_rc="$(slackware_rc_name "$_nse_name")"
      [ -f "$DWL_NATIVE_ETC/rc.d/rc.$_nse_rc" ] || {
        case "$_nse_name" in
          dbus) [ -f "$DWL_NATIVE_ETC/rc.d/rc.dbus" ] ;;
          chrony|chronyd) [ -f "$DWL_NATIVE_ETC/rc.d/rc.chronyd" ] ;;
          *) return 1 ;;
        esac
      }
      ;;
    *) return 1 ;;
  esac
}

native_s6_prepare(){
  if command -v s6 >/dev/null 2>&1; then
    sudo s6 repo sync
  elif command -v s6-db-reload >/dev/null 2>&1; then
    sudo s6-db-reload
  else
    return 1
  fi
}

# Prepara un bundle para paquetes que solo traen NAME-srv/NAME-log. No se
# sobrescribe una definicion nativa; adminsv es el area prevista por Artix.
native_s6_ensure_bundle(){
  _nseb_name=$1
  # Reutiliza un bundle nativo, incluso si se llama logind para seatd.
  native_s6_boot_target "$_nseb_name" >/dev/null 2>&1 && return 0
  if [ -f "$DWL_NATIVE_ETC/s6/adminsv/$_nseb_name/type" ] || \
     [ -f "$DWL_NATIVE_ETC/s6/sv/$_nseb_name/type" ]; then
    return 0
  fi
  if [ ! -d "$DWL_NATIVE_ETC/s6/sv/$_nseb_name-srv" ] && \
     [ ! -d "$DWL_NATIVE_ETC/s6/adminsv/$_nseb_name-srv" ]; then
    return 0
  fi
  _nseb_src="$DWL_NATIVE_ETC/s6/sv/$_nseb_name-srv"
  [ -d "$_nseb_src" ] || _nseb_src="$DWL_NATIVE_ETC/s6/adminsv/$_nseb_name-srv"
  sudo mkdir -p "$DWL_NATIVE_ETC/s6/adminsv/$_nseb_name/contents.d" || return 1
  printf 'bundle\n' | sudo tee "$DWL_NATIVE_ETC/s6/adminsv/$_nseb_name/type" >/dev/null || return 1
  sudo touch "$DWL_NATIVE_ETC/s6/adminsv/$_nseb_name/contents.d/$_nseb_name-srv" || return 1
  if [ -d "$DWL_NATIVE_ETC/s6/sv/$_nseb_name-log" ] || [ -d "$DWL_NATIVE_ETC/s6/adminsv/$_nseb_name-log" ]; then
    sudo touch "$DWL_NATIVE_ETC/s6/adminsv/$_nseb_name/contents.d/$_nseb_name-log" || return 1
  fi
}

native_s6_enable_boot(){
  _nseb_name=$1
  native_s6_ensure_bundle "$_nseb_name" || return 1
  _nseb_target="$(native_s6_boot_target "$_nseb_name" 2>/dev/null)" || _nseb_target="$_nseb_name"
  native_s6_prepare || return 1
  if command -v s6 >/dev/null 2>&1; then
    sudo s6 set enable "$_nseb_target" || return 1
    sudo s6 set commit
  elif command -v s6-db-reload >/dev/null 2>&1; then
    # Compatibilidad con las versiones anteriores de Artix que no tienen el
    # frontend s6. No se usa s6-rc -u aqui: enable no debe arrancar en sesion.
    sudo mkdir -p "$DWL_NATIVE_ETC/s6/adminsv/default/contents.d" || return 1
    sudo touch "$DWL_NATIVE_ETC/s6/adminsv/default/contents.d/$_nseb_target" || return 1
    sudo s6-db-reload
  else
    return 1
  fi
}

native_s6_live_install(){
  if command -v s6 >/dev/null 2>&1; then
    sudo s6 live install
  elif command -v s6-db-reload >/dev/null 2>&1; then
    sudo s6-db-reload
  else
    return 1
  fi
}

# En Artix /run/runit/service apunta al runlevel activo. Por eso, durante una
# sesion no debemos enlazar default directamente: runsvdir podria arrancar el
# servicio ya. rc.local se ejecuta antes de runsvchdir/runsvdir y es el hook
# nativo para programar ese enlace para el proximo arranque.
native_runit_hook_clear(){
  _nrhc_name=$1
  sudo rm -f "$DWL_NATIVE_ETC/runit/install-dwl-boot.d/$_nrhc_name"
}

native_runit_hook_register(){
  _nrhr_local="$DWL_NATIVE_ETC/runit/rc.local"
  _nrhr_dir="$DWL_NATIVE_ETC/runit/install-dwl-boot.d"
  _nrhr_marker='# install-dwl: runit boot hooks'
  if [ -f "$_nrhr_local" ] && grep -Fqx "$_nrhr_marker" "$_nrhr_local" 2>/dev/null; then
    sudo chmod 755 "$_nrhr_local"
    return
  fi
  # Un exit anterior impediria que el hook se ejecute; no lo sobrescribimos.
  if [ -f "$_nrhr_local" ] && grep -Eq '^[[:space:]]*exit([[:space:]]|$)' "$_nrhr_local" 2>/dev/null; then
    warn "rc.local de runit termina con exit antes del hook; revisalo manualmente"
    return 1
  fi
  if [ ! -f "$_nrhr_local" ]; then
    sudo mkdir -p "$DWL_NATIVE_ETC/runit" || return 1
    printf '#!/bin/sh\n' | sudo tee "$_nrhr_local" >/dev/null || return 1
  fi
  {
    printf '\n%s\n' "$_nrhr_marker"
    printf 'if [ -d "%s" ]; then\n' "$_nrhr_dir"
    printf '  for _dwl_install_dwl_hook in "%s"/*; do\n' "$_nrhr_dir"
    printf '%s\n' '    [ -f "$_dwl_install_dwl_hook" ] && . "$_dwl_install_dwl_hook"'
    printf '  done\n'
    printf 'fi\n'
  } | sudo tee -a "$_nrhr_local" >/dev/null || return 1
  sudo chmod 755 "$_nrhr_local"
}

native_runit_hook_install(){
  _nrhi_name=$1
  _nrhi_action=$2
  _nrhi_target="$(native_runit_boot_target "$_nrhi_name" 2>/dev/null)" || _nrhi_target="$_nrhi_name"
  _nrhi_dir="$DWL_NATIVE_ETC/runit/install-dwl-boot.d"
  _nrhi_file="$_nrhi_dir/$_nrhi_name"
  sudo mkdir -p "$_nrhi_dir" || return 1
  if [ "$_nrhi_action" = "enable" ]; then
    _nrhi_src="$(native_runit_source_dir "$_nrhi_target")" || return 1
    {
      printf '# install-dwl: runit %s %s\n' "$_nrhi_action" "$_nrhi_name"
      printf 'mkdir -p "%s"\n' "$DWL_NATIVE_ETC/runit/runsvdir/default"
      printf 'ln -sfn "%s" "%s"\n' "$_nrhi_src" "$DWL_NATIVE_ETC/runit/runsvdir/default/$_nrhi_target"
    } | sudo tee "$_nrhi_file" >/dev/null || return 1
  else
    {
      printf '# install-dwl: runit %s %s\n' "$_nrhi_action" "$_nrhi_name"
      printf 'rm -f "%s"\n' "$DWL_NATIVE_ETC/runit/runsvdir/default/$_nrhi_target"
      if [ "$_nrhi_target" != "$_nrhi_name" ]; then
        printf 'rm -f "%s"\n' "$DWL_NATIVE_ETC/runit/runsvdir/default/$_nrhi_name"
      fi
    } | sudo tee "$_nrhi_file" >/dev/null || return 1
  fi
  native_runit_hook_register
}

native_runit_enable_boot(){
  _nrb_name=$1
  if [ "${IN_SESSION:-0}" -eq 1 ]; then
    native_runit_hook_install "$_nrb_name" enable
    return
  fi
  _nrb_target="$(native_runit_boot_target "$_nrb_name")" || return 1
  _nrb_src="$(native_runit_source_dir "$_nrb_target")" || return 1
  sudo mkdir -p "$DWL_NATIVE_ETC/runit/runsvdir/default" || return 1
  sudo ln -sfn "$_nrb_src" "$DWL_NATIVE_ETC/runit/runsvdir/default/$_nrb_target" || return 1
  native_runit_hook_clear "$_nrb_name"
}

native_runit_enable_now(){
  _nren_name=$1
  _nren_target="$(native_runit_boot_target "$_nren_name")" || return 1
  _nren_src="$(native_runit_source_dir "$_nren_target")" || return 1
  sudo mkdir -p "$DWL_NATIVE_ETC/runit/runsvdir/default" || return 1
  sudo ln -sfn "$_nren_src" "$DWL_NATIVE_ETC/runit/runsvdir/default/$_nren_target" || return 1
  _nren_active="$(native_runit_active_dir)" || return 1
  sudo mkdir -p "$_nren_active" || return 1
  sudo ln -sfn "$_nren_src" "$_nren_active/$_nren_target" || return 1
  sudo rm -f "$_nren_src/down" "$_nren_active/$_nren_target/down" 2>/dev/null || true
  native_runit_hook_clear "$_nren_name"
}

# rc.M de Slackware invoca explicitamente rc.messagebus y rc.elogind, pero no
# todos los scripts rc.*. Para chrony, seatd o un alias local hacemos la llamada
# en rc.local; el bit executables del script sigue siendo el interruptor de
# habilitacion, igual que para los servicios nativos de rc.M.
slackware_enable_rc_local(){
  _swrel_name=$1
  _swrel_rc="$(slackware_rc_name "$_swrel_name")"
  _swrel_script="$DWL_NATIVE_ETC/rc.d/rc.$_swrel_rc"
  _swrel_local="$DWL_NATIVE_ETC/rc.d/rc.local"
  [ -f "$_swrel_script" ] || return 1
  slackware_rc_has_action "$_swrel_script" start || return 1
  if [ ! -f "$_swrel_local" ]; then
    printf '#!/bin/sh\n# Startup local de Slackware.\n' | sudo tee "$_swrel_local" >/dev/null || return 1
  fi
  if ! sudo grep -Fq "$_swrel_script start" "$_swrel_local" 2>/dev/null; then
    {
      printf '\n# install-dwl: %s\n' "$_swrel_name"
      printf 'if [ -x %s ]; then\n' "$_swrel_script"
      printf '  %s start\n' "$_swrel_script"
      printf 'fi\n# fin install-dwl: %s\n' "$_swrel_name"
    } | sudo tee -a "$_swrel_local" >/dev/null || return 1
  fi
  sudo chmod 755 "$_swrel_local"
}

slackware_disable_rc_local(){
  _swdr_name=$1
  _swdr_local="$DWL_NATIVE_ETC/rc.d/rc.local"
  _swdr_script="$DWL_NATIVE_ETC/rc.d/rc.$(slackware_rc_name "$_swdr_name")"
  if [ -f "$_swdr_local" ]; then
    _swdr_start="$(sudo grep -c "^# install-dwl: $_swdr_name\$" "$_swdr_local" 2>/dev/null)" || _swdr_start=0
    _swdr_end="$(sudo grep -c "^# fin install-dwl: $_swdr_name\$" "$_swdr_local" 2>/dev/null)" || _swdr_end=0
    if [ "$_swdr_start" -ne "$_swdr_end" ]; then
      warn "Bloque install-dwl incompleto en rc.local para $_swdr_name; no se modifico"
      return 1
    fi
    if [ "$_swdr_start" -gt 0 ]; then
      sudo sed -i "/^# install-dwl: $_swdr_name\$/,/^# fin install-dwl: $_swdr_name\$/d" "$_swdr_local" || return 1
    fi
  fi
  if [ -f "$_swdr_script" ]; then
    sudo chmod -x "$_swdr_script" || return 1
  fi
  return 0
}

slackware_disable_greetd_boot(){
  _swdg_local="$DWL_NATIVE_ETC/rc.d/rc.4.local"
  _swdg_boot="$DWL_NATIVE_ETC/rc.d/rc.4.greetd"
  [ -f "$_swdg_local" ] || return 0
  # Solo retiramos una copia exacta del hook SBo. Si el administrador agrego
  # otra activacion, conservamos el archivo y dejamos la decision en sus manos.
  if [ -f "$_swdg_boot" ] && cmp -s "$_swdg_local" "$_swdg_boot"; then
    sudo rm -f "$_swdg_local"
    return
  fi
  warn "rc.4.local tiene una configuracion personalizada de greetd; no se modifico"
  return 1
}

native_openrc_boot_exists(){
  _noe_name=$1
  for _noe_dir in "$DWL_NATIVE_ETC/runlevels/boot" "$DWL_NATIVE_ETC/runlevels/default"; do
    if [ -e "$_noe_dir/$_noe_name" ] || [ -L "$_noe_dir/$_noe_name" ]; then
      return 0
    fi
  done
  return 1
}

native_init_enable_boot(){
  _nieb_name=$1
  case "$INIT_SYS" in
    openrc)
      native_openrc_boot_exists "$_nieb_name" && return 0
      sudo rc-update add "$_nieb_name" default >/dev/null 2>&1
      _nieb_rc=$?
      [ "$_nieb_rc" -eq 0 ] && return 0
      # rc-update puede devolver error si ya estaba habilitado.
      sudo rc-update show default 2>/dev/null | grep -Eq "(^|[[:space:]])$_nieb_name([[:space:]]|$)"
      ;;
    runit) native_runit_enable_boot "$_nieb_name" ;;
    s6) native_s6_enable_boot "$_nieb_name" ;;
    dinit)
      _nieb_target="$(native_dinit_boot_target "$_nieb_name")" || return 1
      _nieb_src="$(native_dinit_definition "$_nieb_target")" || return 1
      # En sesion activa no se usa dinitctl enable: esa orden tambien arranca.
      sudo mkdir -p "$DWL_NATIVE_ETC/dinit.d/boot.d" || return 1
      sudo ln -sfn "$_nieb_src" "$DWL_NATIVE_ETC/dinit.d/boot.d/$_nieb_target"
      ;;
    slackware)
      # greetd no usa el script de control start: su mecanismo nativo es rc.4.greetd
      # copiado a rc.4.local. seatd solo proporciona libseat, no un daemon
      # que deba habilitarse junto a elogind.
      if [ "$_nieb_name" = "greetd" ]; then
        slackware_enable_greetd_boot
        return
      fi
      if [ "$_nieb_name" = "seatd" ]; then
        warn "seatd no se habilita como daemon en Slackware"
        return 1
      fi
      _nieb_rc="$(slackware_rc_name "$_nieb_name")"
      _nieb_script="$DWL_NATIVE_ETC/rc.d/rc.$_nieb_rc"
      [ -f "$_nieb_script" ] || return 1
      sudo chmod +x "$_nieb_script" || return 1
      case "$_nieb_name" in
        dbus)
          # rc.M ya llama a rc.messagebus; rc.dbus es un alias local y necesita
          # su propia llamada en rc.local.
          [ "$_nieb_rc" = "messagebus" ] || slackware_enable_rc_local dbus
          ;;
        chrony|chronyd) slackware_enable_rc_local "$_nieb_name" ;;
      esac
      ;;
    *) return 1 ;;
  esac
}

native_init_disable_boot(){
  _nidb_name=$1
  case "$INIT_SYS" in
    openrc)
      sudo rc-update del "$_nidb_name" boot >/dev/null 2>&1 || true
      sudo rc-update del "$_nidb_name" default >/dev/null 2>&1 || true
      ;;
    runit)
      if [ "${IN_SESSION:-0}" -eq 1 ]; then
        native_runit_hook_install "$_nidb_name" disable
      else
        _nidb_target="$(native_runit_boot_target "$_nidb_name" 2>/dev/null)" || _nidb_target="$_nidb_name"
        sudo rm -f "$DWL_NATIVE_ETC/runit/runsvdir/default/$_nidb_target" || return 1
        if [ "$_nidb_target" != "$_nidb_name" ]; then
          sudo rm -f "$DWL_NATIVE_ETC/runit/runsvdir/default/$_nidb_name" || return 1
        fi
        native_runit_hook_clear "$_nidb_name" || return 1
      fi
      ;;
    s6)
      _nidb_target="$(native_s6_boot_target "$_nidb_name" 2>/dev/null)" || _nidb_target="$_nidb_name"
      if command -v s6 >/dev/null 2>&1; then
        sudo s6 set disable "$_nidb_target" >/dev/null 2>&1 || true
        sudo s6 set commit >/dev/null 2>&1 || true
      elif command -v s6-db-reload >/dev/null 2>&1; then
        sudo rm -f "$DWL_NATIVE_ETC/s6/adminsv/default/contents.d/$_nidb_target"
        sudo s6-db-reload >/dev/null 2>&1 || true
      fi
      ;;
    dinit)
      _nidb_target="$(native_dinit_boot_target "$_nidb_name" 2>/dev/null)" || _nidb_target="$_nidb_name"
      sudo rm -f "$DWL_NATIVE_ETC/dinit.d/boot.d/$_nidb_target"
      ;;
    slackware)
      case "$_nidb_name" in
        greetd) slackware_disable_greetd_boot ;;
        seatd)
          warn "seatd no se habilita como daemon en Slackware"
          return 1
          ;;
        *)
          slackware_disable_rc_local "$_nidb_name" || return 1
          ;;
      esac
      ;;
    *) return 1 ;;
  esac
}

slackware_reject_live_service(){
  case "$1" in
    seatd)
      warn "seatd no se inicia como daemon en Slackware; proporciona libseat"
      return 1
      ;;
    greetd)
      warn "greetd se activa al entrar en runlevel 4; no se ejecuta el script de control"
      return 1
      ;;
  esac
  return 0
}

native_init_start(){
  _nis_name=$1
  case "$INIT_SYS" in
    openrc) sudo rc-service "$_nis_name" start ;;
    runit)
      _nis_target="$(native_runit_boot_target "$_nis_name")" || return 1
      _nis_src="$(native_runit_source_dir "$_nis_target")" || return 1
      _nis_active="$(native_runit_active_dir)" || return 1
      # La activacion en vivo es una operacion aparte de enable_boot. Si el
      # runlevel activo no es default, enlazamos aqui solo el directorio activo.
      sudo mkdir -p "$_nis_active" || return 1
      sudo ln -sfn "$_nis_src" "$_nis_active/$_nis_target" || return 1
      sudo rm -f "$_nis_src/down" "$_nis_active/$_nis_target/down" 2>/dev/null || true
      sudo sv start "$_nis_active/$_nis_target"
      ;;
    s6)
      _nis_target="$(native_s6_boot_target "$_nis_name" 2>/dev/null)" || _nis_target="$_nis_name"
      if ! sudo s6 live start "$_nis_target"; then
        if [ -d "$DWL_NATIVE_ETC/s6/sv/$_nis_name-srv" ] || [ -d "$DWL_NATIVE_ETC/s6/adminsv/$_nis_name-srv" ]; then
          sudo s6 process start "$_nis_name-srv"
        else
          return 1
        fi
      fi
      ;;
    dinit)
      _nis_target="$(native_dinit_boot_target "$_nis_name")" || return 1
      sudo dinitctl start "$_nis_target"
      ;;
    slackware)
      slackware_reject_live_service "$_nis_name" || return 1
      _nis_rc="$(slackware_rc_name "$_nis_name")"
      _nis_script="$DWL_NATIVE_ETC/rc.d/rc.$_nis_rc"
      slackware_rc_has_action "$_nis_script" start || return 1
      sudo "$_nis_script" start
      ;;
    *) return 1 ;;
  esac
}

native_init_stop(){
  _nist_name=$1
  case "$INIT_SYS" in
    openrc) sudo rc-service "$_nist_name" stop ;;
    runit)
      _nist_target="$(native_runit_boot_target "$_nist_name")" || return 1
      _nist_active="$(native_runit_active_dir)" || return 1
      sudo sv down "$_nist_active/$_nist_target"
      ;;
    s6)
      _nist_target="$(native_s6_boot_target "$_nist_name" 2>/dev/null)" || _nist_target="$_nist_name"
      if ! sudo s6 live stop "$_nist_target"; then
        if [ -d "$DWL_NATIVE_ETC/s6/sv/$_nist_name-srv" ] || [ -d "$DWL_NATIVE_ETC/s6/adminsv/$_nist_name-srv" ]; then
          sudo s6 process stop "$_nist_name-srv"
        else
          return 1
        fi
      fi
      ;;
    dinit)
      _nist_target="$(native_dinit_boot_target "$_nist_name")" || return 1
      sudo dinitctl stop "$_nist_target"
      ;;
    slackware)
      slackware_reject_live_service "$_nist_name" || return 1
      _nist_rc="$(slackware_rc_name "$_nist_name")"
      _nist_script="$DWL_NATIVE_ETC/rc.d/rc.$_nist_rc"
      slackware_rc_has_action "$_nist_script" stop || return 1
      sudo "$_nist_script" stop
      ;;
    *) return 1 ;;
  esac
}

native_init_restart(){
  _nir_name=$1
  case "$INIT_SYS" in
    openrc) sudo rc-service "$_nir_name" restart ;;
    runit)
      _nir_target="$(native_runit_boot_target "$_nir_name")" || return 1
      _nir_active="$(native_runit_active_dir)" || return 1
      sudo sv restart "$_nir_active/$_nir_target" || native_init_start "$_nir_name"
      ;;
    s6)
      _nir_target="$(native_s6_boot_target "$_nir_name" 2>/dev/null)" || _nir_target="$_nir_name"
      if ! sudo s6 live restart "$_nir_target" 2>/dev/null; then
        native_init_stop "$_nir_name" >/dev/null 2>&1 || true
        native_init_start "$_nir_name"
      fi
      ;;
    dinit)
      _nir_target="$(native_dinit_boot_target "$_nir_name")" || return 1
      sudo dinitctl restart "$_nir_target"
      ;;
    slackware)
      slackware_reject_live_service "$_nir_name" || return 1
      _nir_rc="$(slackware_rc_name "$_nir_name")"
      _nir_script="$DWL_NATIVE_ETC/rc.d/rc.$_nir_rc"
      slackware_rc_has_action "$_nir_script" restart || return 1
      sudo "$_nir_script" restart
      ;;
    *) return 1 ;;
  esac
}

native_init_status(){
  _nistat_name=$1
  case "$INIT_SYS" in
    openrc) sudo rc-service "$_nistat_name" status ;;
    runit)
      _nistat_target="$(native_runit_boot_target "$_nistat_name")" || return 1
      _nistat_active="$(native_runit_active_dir)" || return 1
      _nistat_out="$(sudo sv status "$_nistat_active/$_nistat_target" 2>&1)"
      _nistat_rc=$?
      printf '%s\n' "$_nistat_out"
      [ "$_nistat_rc" -eq 0 ] && ! printf '%s\n' "$_nistat_out" | grep -Eq '(^|[[:space:]])down(:|[[:space:]])'
      ;;
    s6)
      _nistat_target="$(native_s6_boot_target "$_nistat_name" 2>/dev/null)" || _nistat_target="$_nistat_name"
      if [ -d "$DWL_NATIVE_ETC/s6/sv/$_nistat_name-srv" ] || [ -d "$DWL_NATIVE_ETC/s6/adminsv/$_nistat_name-srv" ]; then
        sudo s6 process status "$_nistat_name-srv"
      else
        sudo s6 live status "$_nistat_target" 2>/dev/null || sudo s6 process status "$_nistat_target"
      fi
      ;;
    dinit)
      _nistat_target="$(native_dinit_boot_target "$_nistat_name")" || return 1
      sudo dinitctl is-started "$_nistat_target"
      ;;
    slackware)
      slackware_reject_live_service "$_nistat_name" || return 1
      _nistat_rc="$(slackware_rc_name "$_nistat_name")"
      _nistat_script="$DWL_NATIVE_ETC/rc.d/rc.$_nistat_rc"
      slackware_rc_has_action "$_nistat_script" status || return 1
      sudo "$_nistat_script" status
      ;;
    *) return 1 ;;
  esac
}

native_init_disable_now(){
  _nidn_name=$1
  case "$INIT_SYS" in
    openrc) native_init_stop "$_nidn_name" >/dev/null 2>&1 || true ;;
    runit)
      _nidn_target="$(native_runit_boot_target "$_nidn_name" 2>/dev/null)" || _nidn_target="$_nidn_name"
      _nidn_active="$(native_runit_active_dir)" || return 0
      sudo sv down "$_nidn_active/$_nidn_target" >/dev/null 2>&1 || true
      sudo rm -f "$_nidn_active/$_nidn_target"
      ;;
    s6) native_init_stop "$_nidn_name" >/dev/null 2>&1 || true ;;
    dinit) native_init_stop "$_nidn_name" >/dev/null 2>&1 || true ;;
    slackware) native_init_stop "$_nidn_name" >/dev/null 2>&1 || true ;;
  esac
}

native_choose_chrony_service(){
  _ncms_chrony=0
  _ncms_chronyd=0
  native_service_exists chrony >/dev/null 2>&1 && _ncms_chrony=1
  native_service_exists chronyd >/dev/null 2>&1 && _ncms_chronyd=1
  if [ "$_ncms_chrony" -eq 1 ] && [ "$_ncms_chronyd" -eq 1 ]; then
    # Si uno ya esta activo, conservamos ese nombre; si ambos estan activos,
    # preferimos el nombre habitual sin crear una segunda definicion.
    if native_init_status chronyd >/dev/null 2>&1 && ! native_init_status chrony >/dev/null 2>&1; then
      printf '%s\n' chronyd
    else
      printf '%s\n' chrony
    fi
  elif [ "$_ncms_chronyd" -eq 1 ]; then
    printf '%s\n' chronyd
  else
    printf '%s\n' chrony
  fi
}

# Elige un solo gestor de sesiones para no activar seatd y elogind a la vez.
# Si ambos ya existen, se conserva el que este activo; si ninguno lo esta, se
# prefiere seatd. Los paquetes ya instalados no se desinstalan aqui.
native_choose_session_manager(){
  # El SlackBuild oficial de Slackware compila seatd con
  # -Dlibseat-logind=elogind. Aqui seatd es una biblioteca/dependencia, no un
  # gestor alternativo que debamos activar junto a elogind.
  if [ "${FAMILIA:-}" = "slackware" ]; then
    printf '%s\n' elogind
    return 0
  fi
  _nscm_seat=0
  _nscm_elog=0
  native_command seatd >/dev/null 2>&1 && _nscm_seat=1
  native_command elogind >/dev/null 2>&1 && _nscm_elog=1
  native_service_exists seatd >/dev/null 2>&1 && _nscm_seat=1
  native_service_exists elogind >/dev/null 2>&1 && _nscm_elog=1
  if [ "$_nscm_seat" -eq 1 ] && [ "$_nscm_elog" -eq 0 ]; then
    printf '%s\n' seatd
  elif [ "$_nscm_elog" -eq 1 ] && [ "$_nscm_seat" -eq 0 ]; then
    printf '%s\n' elogind
  elif [ "$_nscm_seat" -eq 1 ] && [ "$_nscm_elog" -eq 1 ]; then
    if command -v pgrep >/dev/null 2>&1 && pgrep -x elogind >/dev/null 2>&1; then
      printf '%s\n' elogind
    elif command -v pgrep >/dev/null 2>&1 && pgrep -x seatd >/dev/null 2>&1; then
      printf '%s\n' seatd
    elif native_init_status elogind >/dev/null 2>&1; then
      printf '%s\n' elogind
    elif native_init_status seatd >/dev/null 2>&1; then
      printf '%s\n' seatd
    else
      printf '%s\n' seatd
    fi
  else
    printf '%s\n' seatd
  fi
}

# Creamos definicion solamente cuando el paquete no traiga una nativa. Así no
# se pisa un servicio Artix/Alpine/Slackware que ya exista.
native_write_openrc_service(){
  _nwo_name=$1; _nwo_bin=$2; _nwo_args=$3
  [ -f "$DWL_NATIVE_ETC/init.d/$_nwo_name" ] && return 0
  sudo mkdir -p "$DWL_NATIVE_ETC/init.d" "$DWL_NATIVE_VAR/log" || return 1
  sudo tee "$DWL_NATIVE_ETC/init.d/$_nwo_name" >/dev/null <<EOF
#!/sbin/openrc-run
description="$_nwo_name service"
supervisor=supervise-daemon
command="$_nwo_bin"
command_args_foreground="$_nwo_args"
pidfile="$DWL_NATIVE_RUN/$_nwo_name.pid"
output_log="$DWL_NATIVE_VAR/log/$_nwo_name.out.log"
error_log="$DWL_NATIVE_VAR/log/$_nwo_name.err.log"
EOF
  sudo chmod 755 "$DWL_NATIVE_ETC/init.d/$_nwo_name" || return 1
  if [ "$_nwo_name" = "greetd" ]; then
    printf '%s\n' 'depend() {' '  after dbus elogind seatd' '}' | sudo tee -a "$DWL_NATIVE_ETC/init.d/$_nwo_name" >/dev/null || return 1
  fi
}

native_write_runit_service(){
  _nwr_name=$1; _nwr_bin=$2; _nwr_args=$3
  native_runit_source_dir "$_nwr_name" >/dev/null 2>&1 && return 0
  _nwr_dir="$DWL_NATIVE_ETC/runit/sv/$_nwr_name"
  sudo mkdir -p "$_nwr_dir" || return 1
  sudo tee "$_nwr_dir/run" >/dev/null <<EOF
#!/bin/sh
exec $_nwr_bin $_nwr_args
EOF
  sudo chmod 755 "$_nwr_dir/run" || return 1
}

native_write_s6_service(){
  _nws_name=$1; _nws_bin=$2; _nws_args=$3
  native_s6_native_exists "$_nws_name" && return 0
  _nws_dir="$DWL_NATIVE_ETC/s6/adminsv/$_nws_name"
  sudo mkdir -p "$_nws_dir" "$DWL_NATIVE_ETC/s6/adminsv/default/contents.d" || return 1
  printf 'longrun\n' | sudo tee "$_nws_dir/type" >/dev/null || return 1
  sudo tee "$_nws_dir/run" >/dev/null <<EOF
#!/bin/sh
exec $_nws_bin $_nws_args
EOF
  sudo chmod 755 "$_nws_dir/run" || return 1
}

native_write_dinit_service(){
  _nwd_name=$1; _nwd_bin=$2; _nwd_args=$3
  native_dinit_definition "$_nwd_name" >/dev/null 2>&1 && return 0
  sudo mkdir -p "$DWL_NATIVE_ETC/dinit.d" "$DWL_NATIVE_VAR/log/dinit" || return 1
  sudo tee "$DWL_NATIVE_ETC/dinit.d/$_nwd_name" >/dev/null <<EOF
type = process
command = $_nwd_bin $_nwd_args
restart = true
logfile = $DWL_NATIVE_VAR/log/dinit/$_nwd_name.log
EOF
}

native_write_slackware_service(){
  _nwsw_name=$1; _nwsw_bin=$2; _nwsw_args=$3
  if [ "$_nwsw_name" = "seatd" ]; then
    warn "seatd es solo el proveedor de libseat en Slackware; no se crea un daemon"
    return 1
  fi
  if [ "$_nwsw_name" = "greetd" ]; then
    # El arranque SBo usa un script foreground, no el script de control
    # start/stop que se genera para los demas servicios rc.d.
    slackware_write_greetd_boot
    return
  fi
  _nwsw_rc="$(slackware_rc_name "$_nwsw_name")"
  [ -f "$DWL_NATIVE_ETC/rc.d/rc.$_nwsw_rc" ] && return 0
  sudo mkdir -p "$DWL_NATIVE_ETC/rc.d" "$DWL_NATIVE_VAR/log" || return 1
  sudo tee "$DWL_NATIVE_ETC/rc.d/rc.$_nwsw_rc" >/dev/null <<EOF
#!/bin/sh
# Servicio local creado por install-dwl; usa el modelo rc.d de Slackware.
PIDFILE=$DWL_NATIVE_RUN/$_nwsw_name.pid
case "\${1:-}" in
  start)
    if [ -f "\$PIDFILE" ] && kill -0 "\$(cat "\$PIDFILE")" 2>/dev/null; then
      exit 0
    fi
    rm -f "\$PIDFILE"
    $_nwsw_bin $_nwsw_args >>$DWL_NATIVE_VAR/log/$_nwsw_name.log 2>&1 &
    echo \$! > "\$PIDFILE"
    ;;
  stop)
    if [ -f "\$PIDFILE" ]; then
      kill "\$(cat "\$PIDFILE")" 2>/dev/null || true
      rm -f "\$PIDFILE"
    fi
    ;;
  restart)
    \$0 stop
    \$0 start
    ;;
  status)
    if [ -f "\$PIDFILE" ] && kill -0 "\$(cat "\$PIDFILE")" 2>/dev/null; then
      echo "$_nwsw_name running"
      exit 0
    fi
    echo "$_nwsw_name stopped"
    exit 3
    ;;
  *) echo "Uso: \$0 {start|stop|restart|status}" >&2; exit 2 ;;
esac
EOF
  sudo chmod 755 "$DWL_NATIVE_ETC/rc.d/rc.$_nwsw_rc" || return 1
}

native_ensure_service(){
  _nes_name=$1
  if [ "$INIT_SYS" = "slackware" ] && [ "$_nes_name" = "seatd" ]; then
    warn "seatd es solo el proveedor de libseat en Slackware; no se crea ni se activa"
    return 1
  fi
  if [ "$INIT_SYS" = "slackware" ] && [ "$_nes_name" = "greetd" ]; then
    # rc.4.greetd (o un rc.4.local ya preparado) es la definicion nativa.
    # Un rc.greetd antiguo se conserva, pero no se utiliza para el arranque.
    if [ -f "$DWL_NATIVE_ETC/rc.d/rc.4.greetd" ] || \
       { [ -f "$DWL_NATIVE_ETC/rc.d/rc.4.local" ] && \
         grep -q 'greetd' "$DWL_NATIVE_ETC/rc.d/rc.4.local" 2>/dev/null; }; then
      return 0
    fi
  elif native_service_exists "$_nes_name"; then
    return 0
  fi
  _nes_args=""
  case "$_nes_name" in
    dbus)
      _nes_bin="$(native_command dbus-daemon 2>/dev/null)" || _nes_bin="$(native_command dbus 2>/dev/null)" || return 1
      _nes_args="--system --nofork"
      ;;
    seatd)
      _nes_bin="$(native_command seatd 2>/dev/null)" || return 1
      ;;
    elogind)
      _nes_bin="$(native_command elogind 2>/dev/null)" || return 1
      ;;
    chrony|chronyd)
      _nes_bin="$(native_command chronyd 2>/dev/null)" || _nes_bin="$(native_command chrony 2>/dev/null)" || return 1
      _nes_args="-n"
      ;;
    greetd)
      _nes_bin=${GREETD_BIN:-}
      [ -n "$_nes_bin" ] || _nes_bin="$(native_command greetd 2>/dev/null)" || return 1
      _nes_args="-c $DWL_NATIVE_ETC/greetd/config.toml"
      ;;
    *) return 1 ;;
  esac
  case "$INIT_SYS" in
    openrc) native_write_openrc_service "$_nes_name" "$_nes_bin" "$_nes_args" ;;
    runit) native_write_runit_service "$_nes_name" "$_nes_bin" "$_nes_args" ;;
    s6) native_write_s6_service "$_nes_name" "$_nes_bin" "$_nes_args" ;;
    dinit) native_write_dinit_service "$_nes_name" "$_nes_bin" "$_nes_args" ;;
    slackware) native_write_slackware_service "$_nes_name" "$_nes_bin" "$_nes_args" ;;
    *) return 1 ;;
  esac
}

NATIVE_DEFERRED_SERVICES=""
native_defer_service(){
  case " $NATIVE_DEFERRED_SERVICES " in
    *" $1 "*) ;;
    *) NATIVE_DEFERRED_SERVICES="${NATIVE_DEFERRED_SERVICES:+$NATIVE_DEFERRED_SERVICES }$1" ;;
  esac
}

# Helper manual para los casos diferidos. No se ejecuta automaticamente durante
# una sesion abierta; sobre todo evita arrancar greetd sobre la sesion actual.
native_write_enable_helper(){
  if [ "$INIT_SYS" = "slackware" ]; then
    warn "En Slackware greetd se activa al entrar en runlevel 4; no se genera un helper en vivo"
    return 1
  fi
  _nweh_src="$(native_runit_source_dir greetd 2>/dev/null || true)"
  _nweh_active="$(native_runit_active_dir 2>/dev/null || true)"
  {
    printf '%s\n' '#!/bin/sh' 'set -e' '# Activacion manual de greetd para install-dwl.'
    case "$INIT_SYS" in
      openrc)
        printf '%s\n' 'rc-update add greetd default' 'rc-service greetd restart || rc-service greetd start'
        ;;
      runit)
        [ -n "$_nweh_active" ] || return 1
        printf 'ln -sfn %s %s\n' "$_nweh_src" "$DWL_NATIVE_ETC/runit/runsvdir/default/greetd"
        printf 'ln -sfn %s %s\n' "$_nweh_src" "$_nweh_active/greetd"
        printf 'sv start %s || { sleep 1; sv start %s; }\n' "$_nweh_active/greetd" "$_nweh_active/greetd"
        ;;
      s6)
        _nweh_s6target="$(native_s6_boot_target greetd 2>/dev/null)" || _nweh_s6target="greetd"
        printf '%s\n' 's6 repo sync' "s6 set enable $_nweh_s6target" 's6 set commit' 's6 live install' "s6 live start $_nweh_s6target"
        ;;
      dinit)
        _nweh_dsrc="$DWL_NATIVE_ETC/dinit.d/greetd"
        [ -f "$_nweh_dsrc" ] || _nweh_dsrc="$DWL_NATIVE_USR/lib/dinit.d/greetd"
        printf 'mkdir -p %s\n' "$DWL_NATIVE_ETC/dinit.d/boot.d"
        printf 'ln -sfn %s %s\n' "$_nweh_dsrc" "$DWL_NATIVE_ETC/dinit.d/boot.d/greetd"
        printf '%s\n' 'dinitctl start greetd || dinitctl restart greetd'
        ;;
      *) return 1 ;;
    esac
  } | sudo tee "$DWL_NATIVE_LOCAL/sbin/dwl-enable-greetd" >/dev/null || return 1
  sudo chmod 755 "$DWL_NATIVE_LOCAL/sbin/dwl-enable-greetd"
}

# El paquete greetd de SlackBuilds instala rc.4.greetd, que hace exec del
# demonio en primer plano. Lo conservamos como definicion nativa y solo creamos
# una copia si el paquete local no la incluye.
slackware_write_greetd_boot(){
  _sgw_boot="$DWL_NATIVE_ETC/rc.d/rc.4.greetd"
  [ -f "$_sgw_boot" ] && return 0
  _sgw_bin=${GREETD_BIN:-}
  [ -n "$_sgw_bin" ] || _sgw_bin="$(native_command greetd 2>/dev/null)" || return 1
  sudo mkdir -p "$DWL_NATIVE_ETC/rc.d" || return 1
  printf '#!/bin/sh\n# Startup foreground de greetd para Slackware.\nexec %s -c %s/greetd/config.toml\n' \
    "$_sgw_bin" "$DWL_NATIVE_ETC" | sudo tee "$_sgw_boot" >/dev/null || return 1
  sudo chmod 755 "$_sgw_boot"
}

slackware_enable_greetd_boot(){
  _scg_rc4="$DWL_NATIVE_ETC/rc.d/rc.4"
  _scg_local="$DWL_NATIVE_ETC/rc.d/rc.4.local"
  _scg_boot="$DWL_NATIVE_ETC/rc.d/rc.4.greetd"
  [ -f "$_scg_rc4" ] || {
    warn "Falta $_scg_rc4; no se puede programar greetd en el runlevel 4"
    return 1
  }
  # rc.4 oficial executa rc.4.local en lugar de los gestores graficos. No se
  # anade una llamada al final de rc.4: quedaria detras de sus exec.
  if ! grep -q 'rc\.4\.local' "$_scg_rc4" 2>/dev/null; then
    warn "rc.4 no invoca rc.4.local; conservamos el archivo y solicitamos revision manual"
    return 1
  fi
  if [ -f "$_scg_local" ]; then
    # rc.4.local es un hook personalizado: no lo sustituimos por otro DM.
    if ! grep -q 'greetd' "$_scg_local" 2>/dev/null; then
      warn "rc.4.local contiene otro gestor; no se sobrescribio"
      return 1
    fi
    if grep -Eq 'rc\.greetd[[:space:]]+start' "$_scg_local" 2>/dev/null; then
      warn "rc.4.local conserva una activacion antigua de rc.greetd; revisala manualmente"
      return 1
    fi
  else
    # SBo: rc.4.greetd hace exec de greetd y se instala como rc.4.local.
    slackware_write_greetd_boot || {
      warn "No se pudo preparar rc.4.greetd"
      return 1
    }
    sudo cp "$_scg_boot" "$_scg_local" || return 1
  fi
  sudo chmod 755 "$_scg_local" || return 1
  # Runlevel 4 es el equivalente nativo al target graphical de systemd. Si ya
  # era 4 se conserva; no se tocan las entradas de agetty de otras consolas.
  if [ ! -f "$DWL_NATIVE_ETC/inittab" ]; then
    warn "Falta /etc/inittab; no se pudo seleccionar el runlevel 4"
    return 1
  fi
  if grep -q '^id:3:initdefault:' "$DWL_NATIVE_ETC/inittab" 2>/dev/null; then
    sudo sed -i 's|^id:3:initdefault:|id:4:initdefault:|' "$DWL_NATIVE_ETC/inittab" || return 1
  elif grep -q '^id:4:initdefault:' "$DWL_NATIVE_ETC/inittab" 2>/dev/null; then
    :
  else
    warn "No se reconocio el runlevel predeterminado de Slackware; revisa /etc/inittab"
    return 1
  fi
}

native_configure_base_services(){
  _ncbs_session="$(native_choose_session_manager)"
  for _ncbs_svc in dbus "$_ncbs_session" chrony; do
    if [ "$_ncbs_svc" = "chrony" ]; then
      _ncbs_svc="$(native_choose_chrony_service)"
    fi
    if [ "$_ncbs_svc" = "elogind" ] && ! native_service_exists elogind && ! native_command elogind >/dev/null 2>&1; then
      continue
    fi
    if ! native_service_exists "$_ncbs_svc"; then
      if ! native_ensure_service "$_ncbs_svc"; then
        if [ "$_ncbs_svc" = "chrony" ] || [ "$_ncbs_svc" = "chronyd" ] || [ "$_ncbs_svc" = "elogind" ]; then
          warn "Servicio opcional $_ncbs_svc no disponible; se omite"
        else
          warn "No se pudo crear el servicio nativo $_ncbs_svc"
          FINAL_ERROR=1
        fi
        continue
      fi
    fi
    # En runit el runlevel activo puede arrancar el servicio al enlazarlo.
    # Durante una sesion se programa el enlace en rc.local, antes del proximo
    # runsvdir, sin tocar el runlevel activo. En s6, set/commit solo preparan el
    # arranque; live install queda diferido.
    if [ "${IN_SESSION:-0}" -eq 1 ] && [ "$INIT_SYS" = "runit" ]; then
      native_runit_enable_boot "$_ncbs_svc" || continue
      native_defer_service "$_ncbs_svc"
      warn "$_ncbs_svc quedara habilitado en el proximo arranque; no se enlaza ahora"
      continue
    fi
    if ! native_init_enable_boot "$_ncbs_svc"; then
      warn "No se pudo habilitar $_ncbs_svc con $INIT_SYS"
      continue
    fi
    if [ "${IN_SESSION:-0}" -eq 1 ]; then
      native_defer_service "$_ncbs_svc"
      continue
    fi
    if [ "$INIT_SYS" = "s6" ]; then
      native_s6_live_install >/dev/null 2>&1 || warn "No se pudo instalar el estado s6 de $_ncbs_svc"
    fi
    native_init_start "$_ncbs_svc" >/dev/null 2>&1 || warn "No se pudo iniciar $_ncbs_svc con $INIT_SYS"
  done
}

native_configure_greetd(){
  native_ensure_service greetd || {
    warn "No hay una definicion nativa ni se pudo crear el servicio greetd para $INIT_SYS"
    return 1
  }

  # Desactivar otros gestores solo en el arranque. Si hay sesion abierta no se
  # detienen ahora; el helper queda disponible para una activacion manual.
  for _ncg_dm in lightdm gdm gdm3 sddm xdm lxdm ly; do
    if dm_installed "$_ncg_dm"; then
      native_init_disable_boot "$_ncg_dm" || true
      if [ "${IN_SESSION:-0}" -ne 1 ]; then
        native_init_disable_now "$_ncg_dm" || true
      fi
    fi
  done

  if [ "$INIT_SYS" = "slackware" ]; then
    # rc.4.local sustituye el inicio grafico de rc.4 y mantiene greetd en
    # primer plano. No hay un equivalente seguro start/stop para el instalador;
    # el cambio se aplica al siguiente arranque en runlevel 4.
    native_init_enable_boot greetd || return 1
    DEFERRED=1
    GREETD_BOOT_ONLY=1
    warn "greetd quedo configurado en rc.4.local; reinicia para activarlo en runlevel 4"
    return 0
  fi

  if [ "${IN_SESSION:-0}" -eq 1 ]; then
    if [ "$INIT_SYS" = "runit" ]; then
      # rc.local programa el enlace default antes del proximo runsvdir. No
      # enlazamos ahora /run/runit/service: runsvdir podria arrancar greetd ya
      # y cerrar la sesion actual.
      native_runit_enable_boot greetd || return 1
      native_defer_service greetd
      warn "Sesion activa: greetd quedara habilitado en el proximo arranque mediante rc.local"
    else
      native_init_enable_boot greetd || return 1
      native_defer_service greetd
    fi
    DEFERRED=1
    native_write_enable_helper || return 1
    ok "greetd preparado para $INIT_SYS; la sesion actual no se ha detenido"
    return 0
  fi

  native_init_enable_boot greetd || return 1
  if [ "$INIT_SYS" = "s6" ]; then
    native_s6_live_install || return 1
  fi
  # Los nuevos init usan tty7: tty1 conserva su agetty y no hay que matarlo.
  if native_init_status greetd >/dev/null 2>&1; then
    native_init_restart greetd >/dev/null 2>&1 || true
  else
    native_init_start greetd >/dev/null 2>&1 || true
  fi
  sleep 2
  if native_init_status greetd >/dev/null 2>&1; then
    ok "greetd esta activo ($INIT_SYS, tty$GREETD_VT)"
    return 0
  fi
  warn "greetd no respondio a $INIT_SYS; revisa /var/log y el servicio nativo"
  return 1
}

# ---------- Servicios nativos de Devuan ----------

# Durante una instalacion con sesion abierta, runit-services puede ejecutar
# trigger_sv upgrade y reiniciar dbus, seatd o un gestor grafico. policy-rc.d
# es el mecanismo que ese trigger consulta antes de enlazar o reiniciar; tambien
# ayuda a invoke-rc.d con sysvinit/OpenRC. Se instala solo alrededor de APT y
# se restaura en un subshell con trap.
DEV_UAN_POLICY_ACTIVE=0
DEV_UAN_POLICY_BACKUP=""

devuan_policy_restore(){
  [ "${DEV_UAN_POLICY_ACTIVE:-0}" -eq 1 ] || return 0
  _dpr_policy="$DWL_DEVUAN_USR/sbin/policy-rc.d"
  if [ -n "${DEV_UAN_POLICY_BACKUP:-}" ] && { [ -e "$DEV_UAN_POLICY_BACKUP" ] || [ -L "$DEV_UAN_POLICY_BACKUP" ]; }; then
    # mv -f conserva el archivo original (incluido su modo y su symlink) y
    # sustituye solamente nuestra politica temporal.
    sudo mv -f "$DEV_UAN_POLICY_BACKUP" "$_dpr_policy" || {
      warn "No se pudo restaurar $_dpr_policy; la copia esta en $DEV_UAN_POLICY_BACKUP"
      return 1
    }
  else
    sudo rm -f "$_dpr_policy" || return 1
  fi
  DEV_UAN_POLICY_ACTIVE=0
  DEV_UAN_POLICY_BACKUP=""
}

devuan_policy_apt_cleanup(){
  _dpc_status=$?
  trap - 0 2 15
  devuan_policy_restore || _dpc_status=1
  exit "$_dpc_status"
}

devuan_policy_begin(){
  _dpb_policy="$DWL_DEVUAN_USR/sbin/policy-rc.d"
  DEV_UAN_POLICY_ACTIVE=0
  DEV_UAN_POLICY_BACKUP=""
  if [ -e "$_dpb_policy" ] || [ -L "$_dpb_policy" ]; then
    [ -f "$_dpb_policy" ] || [ -L "$_dpb_policy" ] || {
      warn "No se puede sustituir temporalmente la politica de servicios $_dpb_policy"
      return 1
    }
    _dpb_backup="$_dpb_policy.dwl-install-backup.$$"
    [ ! -e "$_dpb_backup" ] && [ ! -L "$_dpb_backup" ] || return 1
    sudo cp -a "$_dpb_policy" "$_dpb_backup" || return 1
    DEV_UAN_POLICY_BACKUP="$_dpb_backup"
  fi
  DEV_UAN_POLICY_ACTIVE=1
  sudo rm -f "$_dpb_policy" 2>/dev/null || {
    devuan_policy_restore
    return 1
  }
  printf '%s\n' '#!/bin/sh' '# install-dwl: denegar arranques/reinicios solo durante APT' 'exit 101' | sudo tee "$_dpb_policy" >/dev/null || {
    devuan_policy_restore
    return 1
  }
  sudo chmod 755 "$_dpb_policy" || {
    devuan_policy_restore
    return 1
  }
}

# Devuelve las lineas Inst, Remv, Purg o Purge de una simulacion APT que
# instalan systemd como daemon,
# su integracion con PAM/NSS o que cambian el init. libsystemd0 es solamente una
# biblioteca y systemd-sysusers/systemd-tmpfiles (incluidas las variantes
# standalone) son utilitarios para sistemas sin systemd; se permiten esas
# excepciones, pero nunca se permite retirar el init activo o instalar uno
# alternativo. Solo se acepta una actualizacion explicita del init ya activo;
# una instalacion nueva de ese paquete tampoco se considera segura.
devuan_apt_forbidden_packages(){
  awk -v active="${INIT_SYS:-unknown}" '
    function base_package(value) {
      sub(/:.*/, "", value)
      return value
    }
    function standalone_utility(pkg) {
      return pkg == "libsystemd0" || pkg == "systemd-sysusers" ||
        pkg == "systemd-tmpfiles" || pkg == "systemd-standalone-sysusers" ||
        pkg == "systemd-standalone-tmpfiles"
    }
    function init_package(pkg) {
      return pkg == "sysvinit-core" || pkg == "sysvinit" ||
        pkg == "sysvinit-utils" || pkg == "sysv-rc" ||
        pkg == "systemd-sysv" || pkg == "openrc" || pkg == "openrc-init" ||
        pkg == "runit" || pkg == "runit-init" || pkg == "finit-sysv" ||
        pkg == "init"
    }
    function active_init_package(pkg) {
      if (active == "sysvinit")
        return pkg == "sysvinit-core" || pkg == "sysvinit" ||
          pkg == "sysvinit-utils" || pkg == "sysv-rc"
      if (active == "openrc") return pkg == "openrc" || pkg == "openrc-init"
      if (active == "runit") return pkg == "runit" || pkg == "runit-init"
      return 0
    }
    {
      if ($1 != "Inst" && $1 != "Remv" && $1 != "Purg" && $1 != "Purge") next
      action = $1
      pkg = base_package($2)
      bad = 0
      if (pkg ~ /^systemd/ || pkg ~ /^libsystemd/ ||
          pkg == "libpam-systemd" || pkg == "libnss-systemd" || pkg == "udev") {
        if (!standalone_utility(pkg)) bad = 1
      }
      if (init_package(pkg)) {
        if (action != "Inst") bad = 1
        else if (!active_init_package(pkg) || $3 !~ /^\[/ || $4 !~ /^\[/) bad = 1
      }
      if (bad) print
    }
  ' "$1"
}

devuan_apt_check_no_systemd(){
  [ "$FAMILIA" = "devuan" ] || return 0
  _dac_log="$(mktemp "${TMPDIR:-/tmp}/dwl-apt-systemd.XXXXXX")" || return 1
  if ! sudo env DEBIAN_FRONTEND=noninteractive apt-get -s "$@" >"$_dac_log" 2>&1; then
    warn "No se pudo simular APT; se cancela la transaccion para no arriesgar el init"
    rm -f "$_dac_log"
    return 1
  fi
  _dac_bad="$(devuan_apt_forbidden_packages "$_dac_log")" || {
    warn "No se pudo analizar la simulacion de APT; se cancela la transaccion"
    rm -f "$_dac_log"
    return 1
  }
  if [ -n "$_dac_bad" ]; then
    warn "APT intentaria instalar systemd o cambiar el init; se cancela la transaccion"
    printf '%s\n' "$_dac_bad" >&2
    rm -f "$_dac_log"
    return 1
  fi
  rm -f "$_dac_log"
  return 0
}

devuan_apt_install(){
  if [ "$FAMILIA" = "devuan" ]; then
    devuan_apt_check_no_systemd "$@" || return 1
  fi
  if [ "$FAMILIA" = "devuan" ] && [ "${IN_SESSION:-0}" -eq 1 ]; then
    (
      devuan_policy_begin || exit 1
      trap 'devuan_policy_apt_cleanup' EXIT
      trap 'exit 130' INT TERM
      sudo env DEBIAN_FRONTEND=noninteractive apt-get "$@"
    )
  else
    sudo env DEBIAN_FRONTEND=noninteractive apt-get "$@"
  fi
}

# Estas funciones solo se llaman cuando FAMILIA=devuan. No instalan OpenRC ni
# runit y no cambian /sbin/init: operan sobre el init que ya esta activo.
# Las rutas prefijadas se usan unicamente para las pruebas con un root temporal.
DWL_DEVUAN_ETC=${DWL_DEVUAN_ETC:-/etc}
DWL_DEVUAN_VAR=${DWL_DEVUAN_VAR:-/var}
DWL_DEVUAN_USR=${DWL_DEVUAN_USR:-/usr}
DWL_DEVUAN_LOCAL=${DWL_DEVUAN_LOCAL:-/usr/local}
DWL_DEVUAN_RUN=${DWL_DEVUAN_RUN:-/run}
DWL_DEVUAN_SBIN=${DWL_DEVUAN_SBIN:-/sbin}

devuan_defer_service(){
  case " $DEV_UAN_DEFERRED_SERVICES " in
    *" $1 "*) ;;
    *) DEV_UAN_DEFERRED_SERVICES="${DEV_UAN_DEFERRED_SERVICES:+$DEV_UAN_DEFERRED_SERVICES }$1" ;;
  esac
}

devuan_defer_disable(){
  case " $DEV_UAN_DEFERRED_DISABLE " in
    *" $1 "*) ;;
    *) DEV_UAN_DEFERRED_DISABLE="${DEV_UAN_DEFERRED_DISABLE:+$DEV_UAN_DEFERRED_DISABLE }$1" ;;
  esac
}

# Desactiva solo los enlaces SysV para la emulacion de runit; no detiene nada.
devuan_disable_sysv_boot(){
  [ -x "$DWL_DEVUAN_ETC/init.d/$1" ] || return 0
  _dds_update_rc="$(devuan_find_binary update-rc.d 2>/dev/null)" || return 0
  sudo "$_dds_update_rc" "$1" disable >/dev/null 2>&1 || true
}

devuan_find_binary(){
  _dfb_name="$1"
  _dfb_path="$(command -v "$_dfb_name" 2>/dev/null)" || _dfb_path=""
  case "$_dfb_path" in
    /*) printf '%s\n' "$_dfb_path"; return 0 ;;
  esac
  for _dfb_dir in "$DWL_DEVUAN_USR/sbin" "$DWL_DEVUAN_USR/bin" "$DWL_DEVUAN_SBIN" /bin "$DWL_DEVUAN_LOCAL/sbin" "$DWL_DEVUAN_LOCAL/bin"; do
    if [ -x "$_dfb_dir/$_dfb_name" ]; then printf '%s\n' "$_dfb_dir/$_dfb_name"; return 0; fi
  done
  return 1
}

# El directorio que runsvdir esta supervisando ahora. No se usa el runlevel
# default como sustituto: enlazar aqui durante una sesion podria arrancar un DM.
devuan_runit_sv(){
  _drsv_bin="$(devuan_find_binary sv 2>/dev/null)" || return 1
  sudo "$_drsv_bin" "$@"
}

devuan_runit_active_dir(){
  # runit-init usa SVDIR=/etc/service y runsvchdir lo enlaza al runlevel
  # activo. Resolver el symlink evita confundir default con el runlevel real.
  if [ -d "$DWL_DEVUAN_ETC/service" ]; then
    _dra_resolved="$(readlink -f "$DWL_DEVUAN_ETC/service" 2>/dev/null)"
    if [ -n "$_dra_resolved" ] && [ -d "$_dra_resolved" ]; then
      printf '%s\n' "$_dra_resolved"
    else
      printf '%s\n' "$DWL_DEVUAN_ETC/service"
    fi
    return 0
  fi
  for _dra_dir in "$DWL_DEVUAN_VAR/service" "$DWL_DEVUAN_RUN/service" "$DWL_DEVUAN_ETC/runit/runsvdir/current"; do
    if [ -d "$_dra_dir" ]; then printf '%s\n' "$_dra_dir"; return 0; fi
  done
  return 1
}

# Directorio que se usara en el proximo arranque (Debian/runit-init).
devuan_runit_default_dir(){
  _drd_level=default
  if [ -r "$DWL_DEVUAN_ETC/runit/default.runsvdir" ]; then
    _drd_level="$(cat "$DWL_DEVUAN_ETC/runit/default.runsvdir" 2>/dev/null)"
  fi
  case "$_drd_level" in ''|*/*|*..*) _drd_level=default ;; esac
  if [ -d "$DWL_DEVUAN_ETC/runit/runsvdir/$_drd_level" ]; then
    printf '%s\n' "$DWL_DEVUAN_ETC/runit/runsvdir/$_drd_level"
    return 0
  fi
  for _drd_dir in "$DWL_DEVUAN_ETC/runit/runsvdir/default" "$DWL_DEVUAN_ETC/service" "$DWL_DEVUAN_VAR/service"; do
    if [ -d "$_drd_dir" ]; then printf '%s\n' "$_drd_dir"; return 0; fi
  done
  devuan_runit_active_dir
}

# DEV_UAN_SVC_DIR queda con el directorio que contiene el script run.
devuan_runit_find(){
  DEV_UAN_SVC_DIR=""
  for _drf_dir in "$DWL_DEVUAN_ETC/sv/$1" "$DWL_DEVUAN_USR/share/runit/sv.current/$1" "$DWL_DEVUAN_USR/share/runit/sv.now/$1" "$DWL_DEVUAN_USR/share/runit/sv.src/$1" "$DWL_DEVUAN_USR/share/runit/sv/$1" "$DWL_DEVUAN_USR/lib/runit/sv/$1"; do
    if [ -f "$_drf_dir/run" ]; then DEV_UAN_SVC_DIR="$_drf_dir"; return 0; fi
  done
  _drf_active="$(devuan_runit_active_dir 2>/dev/null)" || _drf_active=""
  _drf_default="$(devuan_runit_default_dir 2>/dev/null)" || _drf_default=""
  for _drf_base in "$_drf_active" "$_drf_default"; do
    [ -n "$_drf_base" ] || continue
    _drf_link="$_drf_base/$1"
    [ -L "$_drf_link" ] || continue
    _drf_target="$(readlink -f "$_drf_link" 2>/dev/null)"
    if [ -n "$_drf_target" ] && [ -f "$_drf_target/run" ]; then
      DEV_UAN_SVC_DIR="$_drf_target"
      return 0
    fi
  done
  return 1
}

# Materializa una definicion de runit-services en /etc/sv sin modificar el
# paquete. cpsv se invoca con 'a SERVICE' (no con el nombre suelto).
devuan_runit_prepare(){
  devuan_runit_find "$1" || return 1
  _drp_name="$1"
  _drp_dir="$DEV_UAN_SVC_DIR"
  case "$_drp_dir" in
    "$DWL_DEVUAN_ETC/sv/"*) return 0 ;;
  esac
  if [ ! -d "$DWL_DEVUAN_ETC/sv/$_drp_name" ]; then
    sudo mkdir -p "$DWL_DEVUAN_ETC/sv" || return 1
    case "$_drp_dir" in
      "$DWL_DEVUAN_USR/share/runit/sv.current/"*|"$DWL_DEVUAN_USR/share/runit/sv.now/"*)
        # sv.current/sv.now ya son copias materializadas por runit-services.
        sudo cp -a "$_drp_dir" "$DWL_DEVUAN_ETC/sv/$_drp_name" || return 1
        sudo rm -rf "$DWL_DEVUAN_ETC/sv/$_drp_name/supervise" "$DWL_DEVUAN_ETC/sv/$_drp_name/log/supervise" 2>/dev/null || true
        ;;
      *)
        _drp_source="$DWL_DEVUAN_USR/share/runit/sv.src"
        [ -d "$_drp_source/$_drp_name" ] || _drp_source="$DWL_DEVUAN_USR/share/runit/sv"
        _drp_cpsv="$(devuan_find_binary cpsv 2>/dev/null)" || _drp_cpsv=""
        if [ -n "$_drp_cpsv" ]; then
          sudo env CPSV_SOURCE="$_drp_source" CPSV_DEST="$DWL_DEVUAN_ETC/sv" "$_drp_cpsv" a "$_drp_name" >/dev/null 2>&1 || return 1
        else
          # No copiar plantillas con ##bin## o invoke-run sin materializar.
          return 1
        fi
        ;;
    esac
  fi
  devuan_runit_find "$_drp_name" || return 1
  [ "$DEV_UAN_SVC_DIR" = "$DWL_DEVUAN_ETC/sv/$_drp_name" ]
}

# Enlaza un servicio ya materializado. No se llama desde modo diferido.
devuan_runit_enable(){
  devuan_runit_prepare "$1" || return 1
  _dre_name="$1"
  _dre_dir="$DEV_UAN_SVC_DIR"
  _dre_default="$(devuan_runit_default_dir)" || return 1
  _dre_active="$(devuan_runit_active_dir 2>/dev/null)" || _dre_active=""
  [ -d "$_dre_dir" ] && [ -d "$_dre_default" ] || return 1
  for _dre_base in "$_dre_default" "$_dre_active"; do
    [ -n "$_dre_base" ] && [ -d "$_dre_base" ] || continue
    if [ -e "$_dre_base/$_dre_name" ] && [ ! -L "$_dre_base/$_dre_name" ]; then
      warn "No se reemplaza el directorio no simbólicamente enlazado $_dre_base/$_dre_name"
      return 1
    fi
    sudo rm -f "$_dre_base/.$_dre_name" 2>/dev/null || true
    sudo ln -sfn "$_dre_dir" "$_dre_base/$_dre_name" || return 1
  done
  sudo rm -f "$_dre_dir/down" || return 1
}

# Desactivacion inmediata, usada solo fuera de una sesion grafica.
devuan_runit_disable(){
  _drd_name="$1"
  # Fuera de una sesion grafica, evita dejar la instancia SysV corriendo junto
  # a la nueva instancia runit. En sesion activa se usa devuan_defer_disable.
  if [ -x "$DWL_DEVUAN_ETC/init.d/$_drd_name" ]; then
    devuan_sysv_service "$_drd_name" stop >/dev/null 2>&1 || true
  fi
  _drd_dir=""
  if devuan_runit_find "$_drd_name"; then _drd_dir="$DEV_UAN_SVC_DIR"; fi
  _drd_default="$(devuan_runit_default_dir 2>/dev/null)" || _drd_default=""
  _drd_active="$(devuan_runit_active_dir 2>/dev/null)" || _drd_active=""
  if [ -n "$_drd_active" ] && [ -L "$_drd_active/$_drd_name" ]; then
    devuan_runit_sv down "$_drd_active/$_drd_name" >/dev/null 2>&1 || true
  fi
  for _drd_base in "$_drd_default" "$_drd_active"; do
    [ -n "$_drd_base" ] || continue
    if [ -L "$_drd_base/$_drd_name" ]; then sudo rm -f "$_drd_base/$_drd_name"; fi
  done
  if [ -n "$_drd_dir" ] && [ -d "$_drd_dir" ]; then
    sudo touch "$_drd_dir/down" 2>/dev/null || true
    if [ -n "$_drd_default" ] && [ -d "$_drd_default" ]; then
      if [ ! -e "$_drd_default/.$_drd_name" ] || [ -L "$_drd_default/.$_drd_name" ]; then
        sudo ln -sfn "$_drd_dir" "$_drd_default/.$_drd_name" 2>/dev/null || true
      fi
    fi
  fi
  return 0
}

devuan_runit_start(){
  _drs_active="$(devuan_runit_active_dir 2>/dev/null)" || return 1
  [ -e "$_drs_active/$1" ] || return 1
  devuan_runit_sv start "$_drs_active/$1" >/dev/null 2>&1
}

devuan_runit_restart(){
  _drr_active="$(devuan_runit_active_dir 2>/dev/null)" || return 1
  [ -e "$_drr_active/$1" ] || return 1
  devuan_runit_sv restart "$_drr_active/$1" >/dev/null 2>&1 || devuan_runit_start "$1"
}

devuan_runit_status(){
  _drs_active="$(devuan_runit_active_dir 2>/dev/null)" || return 1
  [ -e "$_drs_active/$1" ] || return 1
  devuan_runit_sv status "$_drs_active/$1"
}

devuan_runit_stop(){
  _drt_active="$(devuan_runit_active_dir 2>/dev/null)" || return 1
  [ -e "$_drt_active/$1" ] || return 1
  devuan_runit_sv down "$_drt_active/$1" >/dev/null 2>&1
}

devuan_sysv_service(){
  _dss_path="$(devuan_find_binary service 2>/dev/null)" || _dss_path=""
  if [ -n "$_dss_path" ]; then
    sudo "$_dss_path" "$1" "$2"
  else
    sudo "$DWL_DEVUAN_ETC/init.d/$1" "$2"
  fi
}

devuan_runit_enable_now(){
  # No arrancar dos veces el mismo daemon durante la transicion SysV -> runit.
  if [ -x "$DWL_DEVUAN_ETC/init.d/$1" ]; then
    devuan_sysv_service "$1" stop >/dev/null 2>&1 || true
  fi
  devuan_runit_enable "$1" && devuan_runit_start "$1"
}

# El script SysV de greetd de Debian no siempre implementa status.
devuan_sysv_status(){
  _dsv_service="$(devuan_find_binary service 2>/dev/null)" || _dsv_service=""
  if [ -n "$_dsv_service" ] && sudo "$_dsv_service" "$1" status >/dev/null 2>&1; then
    return 0
  fi
  [ "$1" = "greetd" ] || return 1
  _dsv_pgrep="$(devuan_find_binary pgrep 2>/dev/null)" || return 1
  "$_dsv_pgrep" -x greetd >/dev/null 2>&1
}

devuan_service_available(){
  case "$INIT_SYS" in
    sysvinit|openrc) [ -x "$DWL_DEVUAN_ETC/init.d/$1" ] ;;
    runit) devuan_runit_find "$1" ;;
    *) return 1 ;;
  esac
}

# action: enable, disable, enable-now, start, stop, restart o status.
devuan_service_control(){
  _dsc_svc="$1"
  _dsc_action="$2"
  case "$INIT_SYS" in
    sysvinit)
      [ -x "$DWL_DEVUAN_ETC/init.d/$_dsc_svc" ] || return 1
      case "$_dsc_action" in
        enable|disable|enable-now)
          _dsc_update_rc="$(devuan_find_binary update-rc.d 2>/dev/null)" || return 1
          ;;
      esac
      case "$_dsc_action" in
        enable)
          sudo "$_dsc_update_rc" "$_dsc_svc" defaults >/dev/null 2>&1 && \
            sudo "$_dsc_update_rc" "$_dsc_svc" enable >/dev/null 2>&1
          ;;
        disable) sudo "$_dsc_update_rc" "$_dsc_svc" disable ;;
        enable-now)
          sudo "$_dsc_update_rc" "$_dsc_svc" defaults >/dev/null 2>&1 && \
            sudo "$_dsc_update_rc" "$_dsc_svc" enable >/dev/null 2>&1 && \
            devuan_sysv_service "$_dsc_svc" start
          ;;
        start|stop|restart) devuan_sysv_service "$_dsc_svc" "$_dsc_action" ;;
        status) devuan_sysv_status "$_dsc_svc" ;;
        *) return 1 ;;
      esac
      ;;
    openrc)
      [ -x "$DWL_DEVUAN_ETC/init.d/$_dsc_svc" ] || return 1
      case "$_dsc_action" in
        enable|disable|enable-now) _dsc_rc_update="$(devuan_find_binary rc-update 2>/dev/null)" || return 1 ;;
        start|stop|restart|status) _dsc_rc_service="$(devuan_find_binary rc-service 2>/dev/null)" || return 1 ;;
      esac
      case "$_dsc_action" in
        enable)
          if ! sudo "$_dsc_rc_update" add "$_dsc_svc" default >/dev/null 2>&1; then
            sudo "$_dsc_rc_update" show default 2>/dev/null | grep -Eq "[[:space:]]$_dsc_svc([[:space:]]|$)"
          fi
          ;;
        disable) sudo "$_dsc_rc_update" del "$_dsc_svc" default >/dev/null 2>&1 ;;
        enable-now)
          devuan_service_control "$_dsc_svc" enable && devuan_service_control "$_dsc_svc" start
          ;;
        start|stop|restart) sudo "$_dsc_rc_service" "$_dsc_svc" "$_dsc_action" >/dev/null 2>&1 ;;
        status) sudo "$_dsc_rc_service" "$_dsc_svc" status ;;
        *) return 1 ;;
      esac
      ;;
    runit)
      case "$_dsc_action" in
        enable) devuan_runit_enable "$_dsc_svc" ;;
        disable) devuan_runit_disable "$_dsc_svc" ;;
        enable-now) devuan_runit_enable_now "$_dsc_svc" ;;
        start) devuan_runit_start "$_dsc_svc" ;;
        stop) devuan_runit_stop "$_dsc_svc" ;;
        restart) devuan_runit_restart "$_dsc_svc" ;;
        status) devuan_runit_status "$_dsc_svc" ;;
        *) return 1 ;;
      esac
      ;;
    *) return 1 ;;
  esac
}

# Crea solo servicios base minimos si runit-services no los materializo.
devuan_create_runit_service(){
  _dcr_name="$1"
  # Estas plantillas son de emergencia y deben arrancar en primer plano.
  # El llamador diferido solo las crea cuando no hay un enlace activo que
  # podría activarlas; con sesion abierta nunca se enlazan ni arrancan aquí.
  if [ -f "$DWL_DEVUAN_ETC/sv/$_dcr_name/run" ]; then return 0; fi
  _dcr_bin=""; _dcr_args=""
  case "$_dcr_name" in
    dbus)
      _dcr_bin="$(devuan_find_binary dbus-daemon 2>/dev/null)" || return 1
      _dcr_args="--system --nofork"
      ;;
    seatd)
      _dcr_bin="$(devuan_find_binary seatd 2>/dev/null)" || return 1
      _dcr_args="-g video"
      ;;
    chronyd|chrony)
      _dcr_bin="$(devuan_find_binary "$_dcr_name" 2>/dev/null)" || _dcr_bin="$(devuan_find_binary chronyd 2>/dev/null)" || return 1
      _dcr_args="-n"
      ;;
    *) return 1 ;;
  esac
  [ -n "$_dcr_bin" ] && [ -x "$_dcr_bin" ] || return 1
  sudo mkdir -p "$DWL_DEVUAN_ETC/sv/$_dcr_name" || return 1
  case "$_dcr_name" in
    dbus)
      sudo tee "$DWL_DEVUAN_ETC/sv/$_dcr_name/run" >/dev/null <<EOF
#!/bin/sh
# install-dwl: servicio runit minimo para dbus
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export PATH
[ -d $DWL_DEVUAN_RUN/dbus ] || mkdir -p $DWL_DEVUAN_RUN/dbus
if [ -x $DWL_DEVUAN_USR/bin/dbus-uuidgen ]; then $DWL_DEVUAN_USR/bin/dbus-uuidgen --ensure; fi
exec $_dcr_bin $_dcr_args
EOF
      ;;
    seatd)
      sudo tee "$DWL_DEVUAN_ETC/sv/$_dcr_name/run" >/dev/null <<EOF
#!/bin/sh
# install-dwl: servicio runit minimo para seatd
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export PATH
DAEMON_ARGS="-g video"
[ -r $DWL_DEVUAN_ETC/default/seatd ] && . $DWL_DEVUAN_ETC/default/seatd
exec $_dcr_bin \$DAEMON_ARGS
EOF
      ;;
    chronyd|chrony)
      sudo tee "$DWL_DEVUAN_ETC/sv/$_dcr_name/run" >/dev/null <<EOF
#!/bin/sh
# install-dwl: servicio runit minimo para chrony
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export PATH
DAEMON_OPTS=""
[ -r $DWL_DEVUAN_ETC/default/chrony ] && . $DWL_DEVUAN_ETC/default/chrony
exec $_dcr_bin -n \$DAEMON_OPTS
EOF
      ;;
  esac
  sudo chmod 755 "$DWL_DEVUAN_ETC/sv/$_dcr_name/run"
}

devuan_prepare_runit_service(){
  devuan_runit_prepare "$1" && return 0
  devuan_create_runit_service "$1" || return 1
  devuan_runit_prepare "$1"
}

# Prepara una definicion sin activarla. Si el servicio ya esta enlazado en el
# runsvdir activo, solo se conserva y se difiere; nunca se crea un run nuevo
# debajo de un enlace que runsv podria estar usando.
devuan_prepare_runit_service_deferred(){
  _dprd_name="$1"
  _dprd_active="$(devuan_runit_active_dir 2>/dev/null)" || _dprd_active=""
  if [ -n "$_dprd_active" ] && { [ -e "$_dprd_active/$_dprd_name" ] || [ -L "$_dprd_active/$_dprd_name" ]; }; then
    if [ -f "$_dprd_active/$_dprd_name/run" ]; then
      DEV_UAN_SVC_DIR="$_dprd_active/$_dprd_name"
      return 0
    fi
    devuan_runit_find "$_dprd_name" || {
      warn "No se puede diferir $_dprd_name: el enlace activo no tiene un run valido"
      return 1
    }
    return 0
  fi
  devuan_prepare_runit_service "$_dprd_name"
}

devuan_set_key(){
  _dsk_file="$1"; _dsk_key="$2"; _dsk_value="$3"
  sudo mkdir -p "${_dsk_file%/*}" || return 1
  if grep -q "^[[:space:]]*$_dsk_key[[:space:]]*=" "$_dsk_file" 2>/dev/null; then
    sudo sed -i "s|^[[:space:]]*$_dsk_key[[:space:]]*=.*|$_dsk_key=\"$_dsk_value\"|" "$_dsk_file"
  else
    printf '%s="%s"\n' "$_dsk_key" "$_dsk_value" | sudo tee -a "$_dsk_file" >/dev/null
  fi
}

devuan_configure_keyboard(){
  # XKB usa 'latam', no el nombre de consola 'la-latin1'.
  devuan_set_key "$DWL_DEVUAN_ETC/default/keyboard" XKBLAYOUT "$KB_LAYOUT" || return 1
  if [ "$INIT_SYS" = "openrc" ] && { [ -f "$DWL_DEVUAN_ETC/conf.d/keymaps" ] || [ -x "$DWL_DEVUAN_ETC/init.d/keymaps" ]; }; then
    devuan_set_key "$DWL_DEVUAN_ETC/conf.d/keymaps" keymap "$KB_CONSOLE" || return 1
  fi
  _dk_setupcon="$(devuan_find_binary setupcon 2>/dev/null)" || _dk_setupcon=""
  if [ -n "$_dk_setupcon" ]; then
    sudo "$_dk_setupcon" >/dev/null 2>&1 || warn "setupcon no pudo aplicar el keymap; se aplicara al reiniciar"
  else
    warn "setupcon no esta instalado: el keymap se cargara al reiniciar"
  fi
  # No hay loadkeys ni vconsole.conf aqui: setupcon es el mecanismo nativo.
}

devuan_enable_base_services(){
  for _deb_svc in dbus seatd; do
    if [ "$INIT_SYS" = "runit" ]; then
      devuan_prepare_runit_service_deferred "$_deb_svc" >/dev/null 2>&1 || {
        warn "No se pudo preparar el servicio runit $_deb_svc"
        continue
      }
    fi
    if devuan_service_available "$_deb_svc"; then
      if [ "${IN_SESSION:-0}" -eq 1 ]; then
        if [ "$INIT_SYS" = "runit" ]; then
          devuan_defer_service "$_deb_svc"
        else
          # Cambiar los enlaces no detiene el servicio ni la sesion actual.
          devuan_service_control "$_deb_svc" enable >/dev/null 2>&1 || warn "No se pudo habilitar $_deb_svc para el proximo boot"
        fi
      elif devuan_service_control "$_deb_svc" enable-now; then
        ok "Servicio Devuan ($INIT_SYS) configurado: $_deb_svc"
      else
        warn "No se pudo habilitar/arrancar $_deb_svc con $INIT_SYS"
      fi
    else
      warn "No existe el servicio $_deb_svc para $INIT_SYS"
    fi
  done

  _deb_chrony=""
  for _deb_svc in chronyd chrony; do
    if [ "$INIT_SYS" = "runit" ]; then
      devuan_prepare_runit_service_deferred "$_deb_svc" >/dev/null 2>&1 || continue
    fi
    if devuan_service_available "$_deb_svc"; then _deb_chrony="$_deb_svc"; break; fi
  done
  if [ -n "$_deb_chrony" ]; then
    if [ "${IN_SESSION:-0}" -eq 1 ]; then
      if [ "$INIT_SYS" = "runit" ]; then
        devuan_defer_service "$_deb_chrony"
      else
        devuan_service_control "$_deb_chrony" enable >/dev/null 2>&1 || true
      fi
    else
      devuan_service_control "$_deb_chrony" enable-now >/dev/null 2>&1 \
        || warn "No se pudo habilitar/arrancar $_deb_chrony con $INIT_SYS"
    fi
  else
    warn "No se encontro el servicio chrony/chronyd para $INIT_SYS"
  fi
}

devuan_write_greetd_sysv(){
  _dws_init="$DWL_DEVUAN_ETC/init.d/greetd"
  _dws_daemon=""
  _dws_daemon="$(sed -n 's/^[[:space:]]*DAEMON=//p' "$_dws_init" 2>/dev/null | head -n1 | tr -d '"')"
  if [ -n "$_dws_daemon" ] && [ -x "$_dws_daemon" ]; then GREETD_BIN="$_dws_daemon"; fi
  # Conserva el script nativo. Algunos usan init-d-script u otros helpers y
  # no declaran DAEMON: no se debe sobrescribir sin conocer su daemon real.
  if [ -f "$_dws_init" ] && ! grep -q '^# install-dwl:' "$_dws_init" 2>/dev/null; then
    sudo mkdir -p "$DWL_DEVUAN_ETC/X11" || return 1
    printf '%s\n' "$GREETD_BIN" | sudo tee "$DWL_DEVUAN_ETC/X11/default-display-manager" >/dev/null || return 1
    return 0
  fi
  if [ ! -f "$_dws_init" ] || [ -z "$_dws_daemon" ] || [ ! -x "$_dws_daemon" ]; then
    sudo mkdir -p "$DWL_DEVUAN_ETC/init.d" || return 1
    sudo tee "$_dws_init" >/dev/null <<EOF
#!/bin/sh
# install-dwl: servicio SysV para greetd
### BEGIN INIT INFO
# Provides:          greetd
# Required-Start:    \$local_fs \$remote_fs
# Required-Stop:     \$local_fs \$remote_fs
# Default-Start:     2 3 4 5
# Default-Stop:      0 1 6
# Short-Description: greetd login manager
### END INIT INFO
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
DAEMON="$GREETD_BIN"
PIDFILE=$DWL_DEVUAN_RUN/greetd.pid
NAME=greetd
[ -x "\$DAEMON" ] || exit 0
. /lib/lsb/init-functions
case "\$1" in
  start)
    log_daemon_msg "Starting greetd" "greetd"
    start-stop-daemon --start --quiet --background --make-pidfile --pidfile "\$PIDFILE" --startas "\$DAEMON" -- -c $DWL_DEVUAN_ETC/greetd/config.toml
    log_end_msg \$?
    ;;
  stop)
    log_daemon_msg "Stopping greetd" "greetd"
    start-stop-daemon --stop --quiet --retry=TERM/10/KILL/5 --pidfile "\$PIDFILE" --exec "\$DAEMON"
    _rc=\$?
    rm -f "\$PIDFILE"
    log_end_msg \$_rc
    ;;
  restart|force-reload)
    \$0 stop
    \$0 start
    ;;
  status)
    status_of_proc -p "\$PIDFILE" "\$DAEMON" "\$NAME"
    ;;
  *)
    echo "Usage: \$0 {start|stop|restart|force-reload|status}"
    exit 3
    ;;
esac
EOF
    sudo chmod 755 "$_dws_init" || return 1
  fi
  sudo mkdir -p "$DWL_DEVUAN_ETC/X11" || return 1
  printf '%s\n' "$GREETD_BIN" | sudo tee "$DWL_DEVUAN_ETC/X11/default-display-manager" >/dev/null || return 1
}

devuan_write_greetd_openrc(){
  _dwgo_run="$(devuan_find_binary openrc-run 2>/dev/null)" || return 1
  _dwgo_init="$DWL_DEVUAN_ETC/init.d/greetd"
  # Si el paquete ya proporciona openrc-run, es preferible conservarlo. El
  # backup SysV se mantiene aparte y no se ejecuta como servicio OpenRC.
  if [ -f "$_dwgo_init" ] && ! grep -q '^# install-dwl:' "$_dwgo_init" 2>/dev/null; then
    if grep -q 'openrc-run' "$_dwgo_init" 2>/dev/null; then
      return 0
    fi
    if [ ! -e "$_dwgo_init.pre-dwl" ]; then sudo cp -a "$_dwgo_init" "$_dwgo_init.pre-dwl" || return 1; fi
  fi
  sudo mkdir -p "$DWL_DEVUAN_ETC/init.d" || return 1
  sudo tee "$_dwgo_init" >/dev/null <<EOF
#!$_dwgo_run
# install-dwl: servicio OpenRC para greetd
description="greetd login manager"
supervisor=supervise-daemon
command="$GREETD_BIN"
command_args_foreground="-c $DWL_DEVUAN_ETC/greetd/config.toml"
pidfile="$DWL_DEVUAN_RUN/greetd.pid"
output_log="$DWL_DEVUAN_VAR/log/greetd.out.log"
error_log="$DWL_DEVUAN_VAR/log/greetd.err.log"

depend() {
  after dbus seatd
}
EOF
  sudo chmod 755 "$_dwgo_init"
}

devuan_write_greetd_runit(){
  _dwr_svdir="$DWL_DEVUAN_ETC/sv/greetd"
  _dwr_svlogd="$(devuan_find_binary svlogd 2>/dev/null)" || _dwr_svlogd=""
  sudo mkdir -p "$_dwr_svdir" || return 1
  if [ -f "$_dwr_svdir/run" ] && ! grep -q '^# install-dwl:' "$_dwr_svdir/run" 2>/dev/null; then
    # Una definicion nativa puede ser la que runsv esta usando. Se conserva
    # completa (incluido su logging) en lugar de reescribirla con una plantilla.
    DEV_UAN_SVC_DIR="$_dwr_svdir"
    return 0
  fi
  # No se toca 'down' ni se enlaza aqui: el llamador decide si es diferido.
  sudo tee "$_dwr_svdir/run" >/dev/null <<RUN
#!/bin/sh
# install-dwl: greetd debe correr como root para VTs y PAM
exec $GREETD_BIN -c $DWL_DEVUAN_ETC/greetd/config.toml 2>&1
RUN
  sudo chmod 755 "$_dwr_svdir/run" || return 1
  if [ -n "$_dwr_svlogd" ]; then
    sudo mkdir -p "$_dwr_svdir/log" "$DWL_DEVUAN_VAR/log/greetd" || return 1
    if [ ! -f "$_dwr_svdir/log/run" ]; then
      sudo tee "$_dwr_svdir/log/run" >/dev/null <<LOG
#!/bin/sh
# install-dwl: log de greetd
mkdir -p $DWL_DEVUAN_VAR/log/greetd
exec $_dwr_svlogd -tt $DWL_DEVUAN_VAR/log/greetd
LOG
      sudo chmod 755 "$_dwr_svdir/log/run"
    fi
  fi
}

# Desactiva solo tty1; tty2..tty6 conservan su agetty/getty.
devuan_disable_tty1(){
  _ddt_stop="$1"
  case "$INIT_SYS" in
    sysvinit|openrc)
      if [ -f "$DWL_DEVUAN_ETC/inittab" ]; then
        sudo sed -i '/^[[:space:]]*[^#].*tty1/s|^|# install-dwl: |' "$DWL_DEVUAN_ETC/inittab"
      fi
      if [ "$INIT_SYS" = "openrc" ]; then
        _ddt_rc_update="$(devuan_find_binary rc-update 2>/dev/null)" || _ddt_rc_update=""
        _ddt_rc_service="$(devuan_find_binary rc-service 2>/dev/null)" || _ddt_rc_service=""
        if [ -n "$_ddt_rc_update" ]; then
          sudo "$_ddt_rc_update" del agetty.tty1 default >/dev/null 2>&1 || true
          sudo "$_ddt_rc_update" del getty.tty1 default >/dev/null 2>&1 || true
        fi
        if [ "$_ddt_stop" = "1" ] && [ -n "$_ddt_rc_service" ]; then
          sudo "$_ddt_rc_service" agetty.tty1 stop >/dev/null 2>&1 || true
          sudo "$_ddt_rc_service" getty.tty1 stop >/dev/null 2>&1 || true
        fi
      elif [ "$_ddt_stop" = "1" ]; then
        _ddt_pkill="$(devuan_find_binary pkill 2>/dev/null)" || _ddt_pkill=""
        [ -z "$_ddt_pkill" ] || sudo "$_ddt_pkill" -f '[g]etty.*tty1' >/dev/null 2>&1 || true
      fi
      ;;
    runit)
      for _ddt_svc in agetty-tty1 getty-tty1 agetty.tty1; do
        if [ "$_ddt_stop" = "1" ]; then
          devuan_runit_disable "$_ddt_svc"
          devuan_disable_sysv_boot "$_ddt_svc"
        else
          # En sesion activa no se toca nada: el helper diferido y sus
          # overrides se instalan despues de validar todo el gancho.
          devuan_defer_disable "$_ddt_svc"
        fi
      done
      ;;
  esac
}

# Comprueba la capacidad que el modo diferido necesita de runit. Una version
# antigua puede no reconocer override-sysv.d; en ese caso no debe crearse el
# gancho, porque la emulacion SysV podria ejecutar los servicios antes que el.
devuan_runit_sysv_overrides_supported(){
  _drso_dirs="$DWL_DEVUAN_USR/lib/runit $DWL_DEVUAN_USR/share/runit"
  if [ "$DWL_DEVUAN_USR" = "/usr" ]; then
    _drso_dirs="$_drso_dirs /lib/runit /usr/lib/runit"
  fi
  _drso_script=""
  for _drso_dir in $_drso_dirs; do
    if [ -r "$_drso_dir/run_sysv_scripts" ]; then
      _drso_script="$_drso_dir/run_sysv_scripts"
      break
    fi
  done
  [ -n "$_drso_script" ] || return 1
  grep -q 'override-sysv.d' "$_drso_script"
}

# Helper de boot: solo enlaces y archivos down. No ejecuta sv, trigger_sv,
# rc-service, systemctl ni reinicia servicios durante la sesion actual. Al
# instalarlo tambien se bloquean los scripts SysV de esos servicios con los
# overrides oficiales de runit, para que la emulacion no los active por su cuenta.
devuan_install_runit_deferred(){
  (
    _dirdef_created_blocks=""
    _dirdef_cleanup(){
      _drc_status=$?
      trap - 0 2 15
      if [ "$_drc_status" -ne 0 ] && [ -n "$_dirdef_created_blocks" ]; then
        for _drc_block in $_dirdef_created_blocks; do
          sudo rm -f "$_drc_block" 2>/dev/null || true
        done
      fi
      exit "$_drc_status"
    }
    trap '_dirdef_cleanup' EXIT
    trap 'exit 130' INT TERM
  if [ ! -f "$DWL_DEVUAN_ETC/runit/2" ]; then
    warn "runit-init no tiene /etc/runit/2; no se puede programar la activacion diferida"
    return 1
  fi
  if [ -e "$DWL_DEVUAN_ETC/runit/no.emulate.sysv" ] || [ -L "$DWL_DEVUAN_ETC/runit/no.emulate.sysv" ]; then
    warn "runit tiene no.emulate.sysv; no se puede usar el gancho SysV diferido"
    return 1
  fi
  if ! devuan_runit_sysv_overrides_supported; then
    warn "runit no permite verificar override-sysv.d; se cancela el modo diferido"
    return 1
  fi
  _dirdef_level=default
  if [ -r "$DWL_DEVUAN_ETC/runit/default.runsvdir" ]; then
    _dirdef_level="$(cat "$DWL_DEVUAN_ETC/runit/default.runsvdir" 2>/dev/null)"
  fi
  if [ "$_dirdef_level" = "solo" ]; then
    warn "runit esta en el runlevel solo: no ejecuta rc2.d; no se puede diferir la activacion"
    return 1
  fi
  _dirdef_update_rc="$(devuan_find_binary update-rc.d 2>/dev/null)" || {
    warn "Falta update-rc.d; no se puede programar la activacion diferida"
    return 1
  }
  _dirdef_enable="${DEV_UAN_DEFERRED_SERVICES:-}"
  case " $_dirdef_enable " in
    *" greetd "*) ;;
    *) _dirdef_enable="${_dirdef_enable:+$_dirdef_enable }greetd" ;;
  esac
  _dirdef_disable="${DEV_UAN_DEFERRED_DISABLE:-}"
  for _dirdef_svc in lightdm gdm gdm3 sddm xdm lxdm ly agetty-tty1 getty-tty1 agetty.tty1; do
    case " $_dirdef_disable " in *" $_dirdef_svc "*) ;; *) _dirdef_disable="${_dirdef_disable:+$_dirdef_disable }$_dirdef_svc" ;; esac
  done
  sudo mkdir -p "$DWL_DEVUAN_ETC" "$DWL_DEVUAN_ETC/init.d" "$DWL_DEVUAN_LOCAL/sbin" || return 1
  _dirdef_override="$DWL_DEVUAN_ETC/runit/override-sysv.d"
  sudo mkdir -p "$_dirdef_override" || return 1
  for _dirdef_svc in $_dirdef_enable $_dirdef_disable; do
    _dirdef_block="$_dirdef_override/$_dirdef_svc.block"
    if [ -e "$_dirdef_block" ]; then
      [ -f "$_dirdef_block" ] || {
        warn "No se puede usar el override SysV $_dirdef_block"
        return 1
      }
    elif [ -L "$_dirdef_block" ]; then
      warn "El override SysV $_dirdef_block es un enlace roto; se cancela el modo diferido"
      return 1
    else
      _dirdef_created_blocks="${_dirdef_created_blocks:+$_dirdef_created_blocks }$_dirdef_block"
      printf '%s\n' '# install-dwl: el servicio lo gestiona el helper diferido' | sudo tee "$_dirdef_block" >/dev/null || return 1
    fi
  done
  {
    printf 'ENABLE_SERVICES="%s"\n' "$_dirdef_enable"
    printf 'DISABLE_SERVICES="%s"\n' "$_dirdef_disable"
  } | sudo tee "$DWL_DEVUAN_ETC/dwl-devuan-runit-deferred.conf" >/dev/null || return 1

  # El helper solo cambia enlaces y down. ROOT permite probarlo sin root real.
  sudo tee "$DWL_DEVUAN_LOCAL/sbin/dwl-devuan-runit-deferred" >/dev/null <<'EOF'
#!/bin/sh
# install-dwl: activacion diferida de runit, ejecutada antes de runsvdir
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export PATH
ROOT=${DWL_DEVUAN_ROOT:-}
ETC=$ROOT/etc
VAR=$ROOT/var
USR=$ROOT/usr
CONF=$ETC/dwl-devuan-runit-deferred.conf
[ -r "$CONF" ] || exit 0
. "$CONF"
# En rc2.d runsvchdir ya ha seleccionado el runlevel; /etc/service es la
# fuente de verdad, no una suposicion de que siempre sea "default".
if [ -d "$ETC/service" ]; then
  DEFAULT=$(readlink -f "$ETC/service" 2>/dev/null)
  [ -n "$DEFAULT" ] && [ -d "$DEFAULT" ] || DEFAULT=$ETC/service
else
  DEFAULT=$ETC/runit/runsvdir/default
  if [ -r "$ETC/runit/default.runsvdir" ]; then
    _runlevel=$(cat "$ETC/runit/default.runsvdir" 2>/dev/null)
    case "$_runlevel" in ''|*/*|*..*) _runlevel=default ;; esac
    [ -d "$ETC/runit/runsvdir/$_runlevel" ] && DEFAULT=$ETC/runit/runsvdir/$_runlevel
  fi
fi
[ -d "$DEFAULT" ] || DEFAULT=$VAR/service
[ -d "$DEFAULT" ] || exit 0

service_dir(){
  # Si ya hay un enlace, conserva su definicion nativa. Las plantillas de
  # /etc/sv solo son el fallback cuando el servicio todavia no esta enlazado.
  if [ -L "$DEFAULT/$1" ]; then
    d=$(readlink -f "$DEFAULT/$1" 2>/dev/null)
    [ -n "$d" ] && [ -f "$d/run" ] && { printf '%s\n' "$d"; return 0; }
  fi
  for d in "$ETC/sv/$1" "$USR/share/runit/sv.current/$1" "$USR/share/runit/sv.now/$1" "$USR/share/runit/sv.src/$1" "$USR/share/runit/sv/$1" "$USR/lib/runit/sv/$1"; do
    [ -f "$d/run" ] && { printf '%s\n' "$d"; return 0; }
  done
  return 1
}

for svc in $ENABLE_SERVICES; do
  # Un directorio real no es un enlace administrado por runit-services: no se
  # toca ni su down, aunque aparezca en el runlevel de destino.
  if [ -e "$DEFAULT/$svc" ] && [ ! -L "$DEFAULT/$svc" ]; then
    printf 'dwl-devuan: se conserva el directorio manual %s/%s\n' "$DEFAULT" "$svc" >&2
    continue
  fi
  dir=$(service_dir "$svc") || continue
  rm -f "$DEFAULT/.$svc" "$dir/down"
  if [ -L "$DEFAULT/$svc" ] || [ ! -e "$DEFAULT/$svc" ]; then
    ln -sfn "$dir" "$DEFAULT/$svc"
  fi
done

for svc in $DISABLE_SERVICES; do
  if [ -e "$DEFAULT/$svc" ] && [ ! -L "$DEFAULT/$svc" ]; then
    printf 'dwl-devuan: se conserva el directorio manual %s/%s\n' "$DEFAULT" "$svc" >&2
    continue
  fi
  dir=$(service_dir "$svc" 2>/dev/null) || dir=""
  if [ -L "$DEFAULT/$svc" ]; then rm -f "$DEFAULT/$svc"; fi
  if [ -n "$dir" ] && { [ ! -e "$DEFAULT/.$svc" ] || [ -L "$DEFAULT/.$svc" ]; }; then
    ln -sfn "$dir" "$DEFAULT/.$svc"
  fi
done
exit 0
EOF
  sudo chmod 755 "$DWL_DEVUAN_LOCAL/sbin/dwl-devuan-runit-deferred" || return 1
  sudo sh -n "$DWL_DEVUAN_LOCAL/sbin/dwl-devuan-runit-deferred" || return 1

  # runit-init ejecuta /etc/rc2.d antes de runsvdir. Este wrapper no edita
  # /etc/runit/2 ni cambia el init; stop es deliberadamente un no-op.
  _dirdef_wrapper="$DWL_DEVUAN_ETC/init.d/dwl-devuan-runit-deferred"
  sudo tee "$_dirdef_wrapper" >/dev/null <<EOF
#!/bin/sh
# install-dwl: gancho SysV para la activacion diferida de runit
### BEGIN INIT INFO
# Provides:          dwl-devuan-runit-deferred
# Required-Start:    \$remote_fs
# Required-Stop:     \$remote_fs
# Default-Start:     2 3 4 5
# Default-Stop:      0 1 6
# Short-Description: Activa los servicios diferidos antes de runsvdir
### END INIT INFO
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
case "\$1" in
  start)
    [ -x $DWL_DEVUAN_LOCAL/sbin/dwl-devuan-runit-deferred ] && $DWL_DEVUAN_LOCAL/sbin/dwl-devuan-runit-deferred
    ;;
  stop|restart|force-reload)
    :
    ;;
  status)
    [ -x $DWL_DEVUAN_LOCAL/sbin/dwl-devuan-runit-deferred ]
    ;;
  *)
    echo "Usage: \$0 {start|stop|restart|force-reload|status}"
    exit 3
    ;;
esac
EOF
  sudo chmod 755 "$_dirdef_wrapper" || return 1
  sudo sh -n "$_dirdef_wrapper" || return 1
  sudo "$_dirdef_update_rc" dwl-devuan-runit-deferred defaults >/dev/null 2>&1 || return 1
  # Defensa adicional solo despues de registrar el helper. Los overrides ya
  # impiden la emulacion; estos enlaces evitan ademas un fallback SysV antiguo.
  for _dirdef_svc in $_dirdef_disable; do
    devuan_disable_sysv_boot "$_dirdef_svc"
  done
    trap - 0 2 15
    return 0
  )
}

devuan_configure_greetd(){
  _dcg_service_run=""
  case "$INIT_SYS" in
    sysvinit) devuan_write_greetd_sysv || return 1 ;;
    openrc) devuan_write_greetd_openrc || return 1 ;;
    runit)
      if [ "${IN_SESSION:-0}" -eq 1 ]; then
        _dcg_active="$(devuan_runit_active_dir 2>/dev/null)" || _dcg_active=""
        _dcg_link=""
        [ -z "$_dcg_active" ] || _dcg_link="$_dcg_active/greetd"
        if [ -n "$_dcg_link" ] && { [ -e "$_dcg_link" ] || [ -L "$_dcg_link" ]; }; then
          # No reescribir un run que runsv ya puede estar usando. Si el enlace
          # esta roto o no tiene run, se aborta en vez de activarlo a medias.
          _dcg_target="$(readlink -f "$_dcg_link" 2>/dev/null)"
          [ -n "$_dcg_target" ] || _dcg_target="$_dcg_link"
          if [ ! -f "$_dcg_target/run" ]; then
            warn "greetd ya esta enlazado en runit pero no tiene un run valido; se conserva sin cambios"
            return 1
          fi
          _dcg_service_run="$_dcg_target/run"
        else
          devuan_write_greetd_runit || return 1
        fi
      else
        devuan_write_greetd_runit || return 1
      fi
      ;;
    *) return 1 ;;
  esac
  if [ "$INIT_SYS" = "runit" ] && [ -z "$_dcg_service_run" ]; then
    _dcg_service_run="$DWL_DEVUAN_ETC/sv/greetd/run"
  fi
  ok "Servicio greetd creado para $INIT_SYS"

  # El script SysV nativo comprueba este archivo; para los otros inits ademas
  # deja constancia del gestor elegido si se vuelve a sysvinit manualmente.
  if [ "$INIT_SYS" != "sysvinit" ]; then
    sudo mkdir -p "$DWL_DEVUAN_ETC/X11" 2>/dev/null || true
    printf '%s\n' "$GREETD_BIN" | sudo tee "$DWL_DEVUAN_ETC/X11/default-display-manager" >/dev/null 2>&1 || true
  fi

  if [ "${IN_SESSION:-0}" -eq 1 ]; then
    devuan_disable_tty1 0
    if [ "$INIT_SYS" = "runit" ]; then
      [ -f "$_dcg_service_run" ] || return 1
      # Si greetd ya esta enlazado en el runsvdir activo, no tocamos su down:
      # hacerlo podria detener el gestor actual. Si no hay enlace, down es seguro.
      _dcg_active="$(devuan_runit_active_dir 2>/dev/null)" || _dcg_active=""
      _dcg_down_created=0
      if [ -z "$_dcg_active" ] || { [ ! -e "$_dcg_active/greetd" ] && [ ! -L "$_dcg_active/greetd" ]; }; then
        [ -e "$DWL_DEVUAN_ETC/sv/greetd/down" ] || _dcg_down_created=1
        sudo touch "$DWL_DEVUAN_ETC/sv/greetd/down" || return 1
      fi
      devuan_defer_service greetd
      if ! devuan_install_runit_deferred; then
        [ "$_dcg_down_created" -eq 0 ] || sudo rm -f "$DWL_DEVUAN_ETC/sv/greetd/down"
        FINAL_ERROR=1
        warn "No se pudo programar runit; la sesion actual no se ha tocado. Revisa el gancho SysV diferido."
        return 1
      fi
    elif ! devuan_service_control greetd enable >/dev/null 2>&1; then
      FINAL_ERROR=1
      warn "No se pudo habilitar greetd con $INIT_SYS"
      return 1
    fi
    DEFERRED=1
    ok "greetd habilitado; arrancara con el proximo reinicio sin interrumpir tu sesion"
    return 0
  fi

  devuan_disable_tty1 1
  if [ "$INIT_SYS" = "runit" ] && [ -x "$DWL_DEVUAN_ETC/init.d/greetd" ]; then
    devuan_sysv_service greetd stop >/dev/null 2>&1 || true
  fi
  if ! devuan_service_control greetd enable >/dev/null 2>&1; then
    FINAL_ERROR=1
    warn "No se pudo habilitar greetd con $INIT_SYS"
    return 1
  fi
  if devuan_service_control greetd status >/dev/null 2>&1; then
    devuan_service_control greetd restart >/dev/null 2>&1 || true
  else
    devuan_service_control greetd start >/dev/null 2>&1 || true
  fi
  _dcg_i=0
  while [ "$_dcg_i" -lt 10 ]; do
    if devuan_service_control greetd status >/dev/null 2>&1; then
      ok "greetd esta activo ($INIT_SYS)"
      return 0
    fi
    _dcg_i=$((_dcg_i+1)); sleep 1
  done
  FINAL_ERROR=1
  warn "greetd no esta activo. Revisa el servicio con $INIT_SYS y $DWL_DEVUAN_VAR/log/greetd.err.log"
  return 1
}

# ---------- Gestor de sesion ya instalado (lightdm, gdm, sddm...) ----------
# Si ya hay uno, se pregunta: cambiarlo a greetd + tuigreet, o dejar el que hay
# (dwl aparece en su menu de sesion). Por defecto (Enter) se deja el que hay.
dm_installed(){
  _dmi_name="$1"
  if [ -L "$DWL_DEVUAN_VAR/service/$_dmi_name" ] || [ -L "$DWL_DEVUAN_ETC/service/$_dmi_name" ] || [ -L "$DWL_DEVUAN_ETC/runit/runsvdir/default/$_dmi_name" ] || [ -f "$DWL_DEVUAN_ETC/init.d/$_dmi_name" ] || [ -f "$DWL_DEVUAN_USR/lib/systemd/system/$_dmi_name.service" ] || [ -f /lib/systemd/system/"$_dmi_name.service" ] || command -v "$_dmi_name" >/dev/null 2>&1; then
    return 0
  fi
  if [ "$FAMILIA" = "devuan" ] && [ "$INIT_SYS" = "runit" ] && devuan_runit_find "$_dmi_name"; then
    return 0
  fi
  if [ "$FAMILIA" = "artix" ] || [ "$FAMILIA" = "alpine" ] || [ "$FAMILIA" = "slackware" ]; then
    native_service_exists "$_dmi_name" && return 0
  fi
  return 1
}
DM_FOUND=""
for DM in lightdm gdm gdm3 sddm xdm lxdm ly; do
  if dm_installed "$DM"; then
    DM_FOUND="$DM_FOUND $DM"
  fi
done
DM_FOUND="${DM_FOUND# }"
USE_GREETD=1
GREETER_OK=1
if { [ "$FAMILIA" = "debian" ] || [ "$FAMILIA" = "devuan" ]; } && ! greeter_repo_available; then GREETER_OK=0; fi
if [ "$GREETER_OK" = 0 ]; then
  USE_GREETD=0
  if [ "$FAMILIA" = "devuan" ]; then
    warn "No hay greetd ni tuigreet en los repos de Devuan: no se configurara greetd."
  else
    warn "tuigreet no esta en los repos de tu distro (Ubuntu 24.04 y Mint no lo traen): no se configura greetd."
  fi
  if [ -n "$DM_FOUND" ]; then
    ok "Se conserva tu gestor de sesion: $DM_FOUND. Elige dwl en su menu."
  else
    warn "No tienes gestor de sesion: instala lightdm o gdm para entrar a dwl."
  fi
elif [ -n "$DM_FOUND" ]; then
  echo
  warn "Ya tienes un gestor de sesion instalado: $DM_FOUND"
  if confirm "Cambiarlo a greetd + tuigreet? (N = dejar $DM_FOUND y elegir dwl en su menu)"; then
    USE_GREETD=1
    info "Se cambiara a greetd + tuigreet (el otro gestor se desactiva, no se desinstala)."
  else
    USE_GREETD=0
    ok "Se mantiene $DM_FOUND. greetd no se configura."
  fi
fi

# ---------- wlroots desde fuente (solo si la distro no trae 0.20.x en sus repos) ----------
# wlroots 0.20.x pide wayland >=1.24, libdrm >=2.4.129, pixman >=0.46, xkbcommon >=1.8
# y wayland-protocols >=1.47. Las distros mas viejas traen versiones mas bajas, asi que
# cada una se comprueba con pkg-config y solo se compila la que no cumple. Las
# dependencias van fijadas por tag; wlroots toma la 0.20.x mas reciente (wlr_ultima_tag).
# Todo va a /usr/local, y PKG_CONFIG_PATH + ld.so.conf lo hacen visible en cualquier distro.
WLR_SRC_DIR=/tmp/dwl-wlroots-src
# apt espera hasta 15 min si otro proceso (gestor de actualizaciones) tiene el candado de dpkg
WLR_LOG=/tmp/dwl-wlroots-build.log

# libinput 1.33 añade LIBINPUT_SWITCH_CAMERA_LENS_COVER. Las tags 0.20.2 y
# 0.20.3 no lo gestionan y compilan con -Werror; este es el parche upstream
# 34faf7a8f48513729856b505324b9dcefc5247c9, incluido aqui para no depender de
# otra descarga. Con libinput anterior el case queda desactivado por Meson.
wlroots_libinput133_fix(){
  _wlp_src="$WLR_SRC_DIR/wlroots"
  [ -f "$_wlp_src/backend/libinput/switch.c" ] || return 1
  if grep -q 'HAVE_LIBINPUT_SWITCH_CAMERA_LENS_COVER' "$_wlp_src/backend/libinput/meson.build" 2>/dev/null \
     && grep -q 'WLR_SWITCH_TYPE_CAMERA_LENS_COVER' "$_wlp_src/include/wlr/types/wlr_switch.h" 2>/dev/null; then
    return 0
  fi
  # No hay que tocar el codigo cuando el sistema no expone el nuevo enum.
  pkg-config --atleast-version=1.33.0 libinput 2>/dev/null || return 0
  _wlp_patch="$WLR_SRC_DIR/libinput-1.33.patch"
  {
    printf '%s\n' \
      'diff --git a/backend/libinput/meson.build b/backend/libinput/meson.build' \
      'index 091b0e0eb..569ec4cce 100644' \
      '--- a/backend/libinput/meson.build' \
      '+++ b/backend/libinput/meson.build' \
      '@@ -33,3 +33,7 @@ internal_config.set10('
    printf ' \t%s\n' \
      "'HAVE_LIBINPUT_SWITCH_KEYPAD_SLIDE'," \
      "libinput.version().version_compare('>=1.30.901')"
    printf ' %s\n' ')'
    printf '%s\n' '+internal_config.set10('
    printf '+\t%s\n' \
      "'HAVE_LIBINPUT_SWITCH_CAMERA_LENS_COVER'," \
      "libinput.version().version_compare('>=1.33.0')"
    printf '%s\n' '+)' \
      'diff --git a/backend/libinput/switch.c b/backend/libinput/switch.c' \
      'index 2055d88f5..5b3747566 100644' \
      '--- a/backend/libinput/switch.c' \
      '+++ b/backend/libinput/switch.c' \
      '@@ -37,6 +37,12 @@ static bool switch_type_from_libinput(enum libinput_switch type, enum wlr_switch'
    printf ' \t\t%s\n' \
      '*out = WLR_SWITCH_TYPE_KEYPAD_SLIDE;' \
      'return true;'
    printf ' %s\n' '#endif'
    printf '%s\n' '+#if HAVE_LIBINPUT_SWITCH_CAMERA_LENS_COVER'
    printf '+\t%s\n' 'case LIBINPUT_SWITCH_CAMERA_LENS_COVER:'
    printf '+\t\t%s\n' \
      '*out = WLR_SWITCH_TYPE_CAMERA_LENS_COVER;' \
      'return true;'
    printf '%s\n' '+#endif' '+'
    printf ' \t%s\n' '}' 'return false;'
    printf ' %s\n' '}'
    printf '%s\n' \
      'diff --git a/include/wlr/types/wlr_switch.h b/include/wlr/types/wlr_switch.h' \
      'index 2b9e91266..0d4c54889 100644' \
      '--- a/include/wlr/types/wlr_switch.h' \
      '+++ b/include/wlr/types/wlr_switch.h' \
      '@@ -37,6 +37,7 @@ enum wlr_switch_type {'
    printf ' \t%s\n' \
      'WLR_SWITCH_TYPE_LID,' \
      'WLR_SWITCH_TYPE_TABLET_MODE,' \
      'WLR_SWITCH_TYPE_KEYPAD_SLIDE,'
    printf '+\t%s\n' 'WLR_SWITCH_TYPE_CAMERA_LENS_COVER,'
    printf ' %s\n' '};' '' 'enum wlr_switch_state {'
  } >"$_wlp_patch"
  if ! git -C "$_wlp_src" apply --check "$_wlp_patch" >>"$WLR_LOG" 2>&1; then
    warn "No se pudo aplicar el parche de libinput 1.33 a wlroots (mira $WLR_LOG)"
    return 1
  fi
  git -C "$_wlp_src" apply "$_wlp_patch" >>"$WLR_LOG" 2>&1 || return 1
  ok "wlroots: compatibilidad con libinput 1.33 aplicada"
}

build_meson(){
  _n="$1"; _u="$2"; _t="$3"; shift 3
  info "Compilando $_n $_t..."
  rm -rf "${WLR_SRC_DIR:?}/$_n"
  git clone -q --depth 1 --branch "$_t" "$_u" "$WLR_SRC_DIR/$_n" >>"$WLR_LOG" 2>&1 || return 1
  if [ "$_n" = "wlroots" ]; then
    wlroots_libinput133_fix || return 1
  fi
  meson setup "$WLR_SRC_DIR/$_n/build" "$WLR_SRC_DIR/$_n" --prefix=/usr/local --buildtype=release "$@" >>"$WLR_LOG" 2>&1 || return 1
  ninja -C "$WLR_SRC_DIR/$_n/build" >>"$WLR_LOG" 2>&1 || return 1
  # El registro lo escribe el usuario; sudo solo ejecuta la instalacion
  # shellcheck disable=SC2024
  sudo ninja -C "$WLR_SRC_DIR/$_n/build" install >>"$WLR_LOG" 2>&1 || return 1
  ok "$_n $_t instalado en /usr/local"
}
meson_ok(){
  case "$(meson --version 2>/dev/null)" in
    1.[4-9].*|1.[1-9][0-9]*|[2-9].*) return 0 ;;
  esac
  return 1
}
# meson >= 1.4 (libxkbcommon 1.13 lo pide). Si el sistema trae uno viejo (Ubuntu 24.04 / Mint 22: 1.3.2),
# se instala uno nuevo aislado en /opt/dwl-meson y se enlaza en /usr/local/bin. El de apt no se toca.
ensure_meson(){
  if meson_ok; then ok "meson $(meson --version) cumple (>= 1.4)"; return 0; fi
  _mv="$(meson --version 2>/dev/null)"; [ -n "$_mv" ] || _mv="no instalado"
  warn "meson $_mv no sirve: libxkbcommon necesita >= 1.4. Instalo uno nuevo aislado en /opt/dwl-meson..."
  if [ "$FAMILIA" = "debian" ] || [ "$FAMILIA" = "devuan" ]; then
    # shellcheck disable=SC2086
    devuan_apt_install $APT_LOCK -y install python3-venv >/dev/null 2>&1 || return 1
  fi
  # El registro lo escribe el usuario; sudo solo ejecuta (como en build_meson)
  # shellcheck disable=SC2024
  sudo python3 -m venv /opt/dwl-meson >>"$WLR_LOG" 2>&1 || return 1
  # shellcheck disable=SC2024
  sudo /opt/dwl-meson/bin/pip install -q 'meson>=1.4' >>"$WLR_LOG" 2>&1 || return 1
  sudo ln -sf /opt/dwl-meson/bin/meson /usr/local/bin/meson
  meson_ok || return 1
  ok "meson $(meson --version) instalado en /opt/dwl-meson"
}
build_wlroots_fuente(){
  _wt="$1"
  mkdir -p "$WLR_SRC_DIR"; : > "$WLR_LOG"
  ensure_meson || { warn "No se pudo conseguir meson >= 1.4 (mira $WLR_LOG)"; return 1; }
  # Los .pc de /usr/local no estan en el camino de pkg-config de todas las distros
  PKG_CONFIG_PATH="/usr/local/lib/pkgconfig:/usr/local/lib64/pkgconfig:/usr/local/lib/x86_64-linux-gnu/pkgconfig:/usr/local/share/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
  export PKG_CONFIG_PATH
  if ! pkg-config --atleast-version=1.24.0 wayland-server 2>/dev/null; then
    build_meson wayland https://gitlab.freedesktop.org/wayland/wayland.git 1.26.0 \
      -Ddocumentation=false -Dtests=false || return 1
  else ok "wayland $(pkg-config --modversion wayland-server) ya cumple"; fi
  if ! pkg-config --atleast-version=1.47 wayland-protocols 2>/dev/null; then
    build_meson wayland-protocols https://gitlab.freedesktop.org/wayland/wayland-protocols.git 1.49 \
      -Dtests=false || return 1
  else ok "wayland-protocols $(pkg-config --modversion wayland-protocols) ya cumple"; fi
  if ! pkg-config --atleast-version=2.4.129 libdrm 2>/dev/null; then
    build_meson libdrm https://gitlab.freedesktop.org/mesa/drm.git libdrm-2.4.134 \
      -Dtests=false -Dman-pages=disabled -Dvalgrind=disabled -Dinstall-test-programs=false \
      -Dintel=disabled -Dradeon=disabled -Damdgpu=disabled -Dnouveau=disabled -Dvmwgfx=disabled \
      -Dfreedreno=disabled -Dvc4=disabled -Detnaviv=disabled -Dtegra=disabled -Domap=disabled -Dexynos=disabled || return 1
  else ok "libdrm $(pkg-config --modversion libdrm) ya cumple"; fi
  if ! pkg-config --atleast-version=0.46.0 pixman-1 2>/dev/null; then
    build_meson pixman https://gitlab.freedesktop.org/pixman/pixman.git pixman-0.46.4 \
      -Dtests=disabled -Ddemos=disabled || return 1
  else ok "pixman $(pkg-config --modversion pixman-1) ya cumple"; fi
  if ! pkg-config --atleast-version=1.8.0 xkbcommon 2>/dev/null; then
    build_meson libxkbcommon https://github.com/xkbcommon/libxkbcommon.git xkbcommon-1.13.2 \
      -Denable-tools=false -Denable-x11=false -Denable-docs=false -Denable-xkbregistry=false -Denable-wayland=false || return 1
  else ok "xkbcommon $(pkg-config --modversion xkbcommon) ya cumple"; fi
  # wlroots 0.20 solo compila el backend DRM si libdisplay-info >= 0.2.0. Ubuntu 24.04 / Mint 22
  # trae 0.1.1: sin esto wlroots se compila SIN DRM y dwl no abre ("disabled at compile-time").
  if ! pkg-config --atleast-version=0.2.0 libdisplay-info 2>/dev/null; then
    build_meson libdisplay-info https://gitlab.freedesktop.org/emersion/libdisplay-info.git 0.2.0 || return 1
  else ok "libdisplay-info $(pkg-config --modversion libdisplay-info) ya cumple"; fi
  build_meson wlroots https://gitlab.freedesktop.org/wlroots/wlroots.git "$_wt" -Dexamples=false || return 1
  # El enlazador dinamico debe ver /usr/local (las distros no lo incluyen todas)
  printf '/usr/local/lib\n/usr/local/lib64\n' | sudo tee /etc/ld.so.conf.d/dwl-wlroots.conf >/dev/null
  sudo ldconfig
  rm -rf "$WLR_SRC_DIR"
  return 0
}

# Devuelve una lista de paquetes sin los nombres indicados. Las listas del
# instalador son separadas por espacios y no contienen comodines.
dwl_filter_packages(){
  _dfp_packages=$1
  shift
  _dfp_result=""
  # shellcheck disable=SC2086
  for _dfp_package in $_dfp_packages; do
    _dfp_keep=1
    for _dfp_omit in "$@"; do
      if [ "$_dfp_package" = "$_dfp_omit" ]; then
        _dfp_keep=0
        break
      fi
    done
    if [ "$_dfp_keep" -eq 1 ]; then
      _dfp_result="${_dfp_result:+$_dfp_result }$_dfp_package"
    fi
  done
  printf '%s\n' "$_dfp_result"
}

# Elige el comando de Super+B entre los navegadores realmente instalados.
# Si Firefox se omite, se prioriza otro navegador; Firefox ya existente queda
# como ultimo recurso para no dejar el atajo sin funcion.
dwl_browser_command(){
  _dbc_alternatives="chromium chromium-browser google-chrome google-chrome-stable brave brave-browser opera opera-stable vivaldi vivaldi-stable microsoft-edge microsoft-edge-stable epiphany qutebrowser midori floorp librewolf"
  if [ "${DWL_SKIP_FIREFOX:-0}" = "1" ]; then
    _dbc_candidates="$_dbc_alternatives firefox firefox-esr"
  else
    _dbc_candidates="firefox firefox-esr $_dbc_alternatives"
  fi
  # shellcheck disable=SC2086
  for _dbc_candidate in $_dbc_candidates; do
    if command -v "$_dbc_candidate" >/dev/null 2>&1; then
      printf '%s\n' "$_dbc_candidate"
      return 0
    fi
  done
  return 1
}

# Nerd Fonts aporta iconos, pero no es necesaria para compilar dwl. Se usa si
# ya esta disponible; si no, se prefiere JetBrains Mono normal y luego monospace.
dwl_font_family(){
  if fc-list 2>/dev/null | grep -qi 'JetBrainsMono Nerd'; then
    printf '%s\n' 'JetBrainsMono Nerd Font'
  elif fc-list 2>/dev/null | grep -qi 'JetBrains Mono'; then
    printf '%s\n' 'JetBrains Mono'
  else
    printf '%s\n' 'monospace'
  fi
}

# Nerd Font para Fedora y Debian: ninguna la empaqueta; se baja la release
# oficial de Nerd Fonts a ~/.local/share/fonts (sin tocarla si ya existe).
nerd_font_github(){
  if [ "${DWL_SKIP_NERD_FONTS:-0}" = "1" ]; then
    info "Nerd Fonts omitida; no se descargara"
    return 0
  fi
  NF_DIR="$REAL_HOME/.local/share/fonts/JetBrainsMonoNerd"
  if fc-list 2>/dev/null | grep -qi "JetBrainsMono Nerd"; then
    ok "JetBrainsMono Nerd Font ya instalada"
    return 0
  fi
  info "Descargando JetBrainsMono Nerd Font (v3.5.1)..."
  # Version fijada + checksum: 'latest' puede cambiar de contenido sin avisar.
  NF_VER="3.5.1"
  NF_URL="https://github.com/ryanoasis/nerd-fonts/releases/download/v${NF_VER}/JetBrainsMono.zip"
  NF_SHA256="fab782a66f7d3019da64f6572db9fc5d3a4bcb19f9fa13e2d8a62e3693d6396e"
  if curl -fsSL --max-time 180 -o /tmp/JetBrainsMono-nf.zip "$NF_URL" \
     && echo "$NF_SHA256  /tmp/JetBrainsMono-nf.zip" | sha256sum -c - >/dev/null 2>&1; then
    sudo -u "$REAL_USER" mkdir -p "$NF_DIR" \
      && sudo -u "$REAL_USER" unzip -oq /tmp/JetBrainsMono-nf.zip -d "$NF_DIR" \
      && sudo -u "$REAL_USER" fc-cache -f "$NF_DIR" >/dev/null 2>&1 \
      && ok "JetBrainsMono Nerd Font v$NF_VER instalada en $NF_DIR"
  else
    warn "No pude verificar/instalar la Nerd Font (checksum o descarga): la barra usara una fuente de respaldo"
  fi
  rm -f /tmp/JetBrainsMono-nf.zip
}

# ---------- Helpers Gentoo: USE flags y transacciones seguras ----------
gentoo_use_atom_lines(){
  for _gu_atom in "$@"; do
    case "$_gu_atom" in
      *\[*)
        _gu_pkg=${_gu_atom%%\[*}
        _gu_flags=${_gu_atom#*\[}
        _gu_flags=${_gu_flags%\]}
        printf '%s %s\n' "$_gu_pkg" "$(printf '%s' "$_gu_flags" | tr ',' ' ')"
        ;;
    esac
  done
}

gentoo_write_use_flags(){
  _gu_tmp=$(mktemp "${TMPDIR:-/tmp}/dwl-gentoo-use.XXXXXX") || return 1
  _gu_missing="$_gu_tmp.missing"
  if ! gentoo_use_atom_lines "$GENTOO_SEATD" "$GENTOO_DBUS" "$GENTOO_PIPEWIRE" "$GENTOO_WIREPLUMBER" >"$_gu_tmp"; then
    rm -f "$_gu_tmp"
    return 1
  fi
  if [ ! -s "$_gu_tmp" ]; then
    rm -f "$_gu_tmp"
    return 0
  fi

  # package.use puede ser un archivo o un directorio. En un directorio se usa
  # un archivo propio, lexicograficamente tardio, sin sobrescribir los demas.
  _gu_dest=${DWL_GENTOO_USE_DEST:-/etc/portage/package.use}
  if [ -d "$_gu_dest" ]; then
    _gu_file="$_gu_dest/zz-dwl"
  elif [ -e "$_gu_dest" ]; then
    _gu_file="$_gu_dest"
  else
    sudo mkdir -p "$_gu_dest" >/dev/null 2>&1 || { rm -f "$_gu_tmp"; return 1; }
    _gu_file="$_gu_dest/zz-dwl"
  fi

  # Anade solo lineas ausentes: repetir el instalador no duplica configuracion.
  : >"$_gu_missing" || { rm -f "$_gu_tmp"; return 1; }
  while IFS= read -r _gu_line; do
    [ -n "$_gu_line" ] || continue
    if ! sudo grep -Fqx "$_gu_line" "$_gu_file" >/dev/null 2>&1; then
      printf '%s\n' "$_gu_line" >>"$_gu_missing" || {
        rm -f "$_gu_tmp" "$_gu_missing"
        return 1
      }
    fi
  done <"$_gu_tmp"
  if [ -s "$_gu_missing" ]; then
    if ! sudo tee -a "$_gu_file" <"$_gu_missing" >/dev/null 2>&1; then
      rm -f "$_gu_tmp" "$_gu_missing"
      return 1
    fi
  fi
  rm -f "$_gu_tmp" "$_gu_missing"
  ok "USE flags de Gentoo configurados en $_gu_file"
}

gentoo_greetd_vt(){
  # OpenRC de Gentoo/Artix/Alpine y los init rc.d de Slackware conservan el
  # agetty de tty1; greetd usa tty7 para no disputarse la consola.
  if [ "${FAMILIA:-}" = "artix" ] || [ "${FAMILIA:-}" = "alpine" ] || \
     [ "${FAMILIA:-}" = "slackware" ] || \
     { [ "${FAMILIA:-}" = "gentoo" ] && [ "${INIT_SYS:-}" = "openrc" ]; }; then
    printf '7\n'
  else
    printf '1\n'
  fi
}

gentoo_firefox_package(){
  if [ "${DWL_SKIP_FIREFOX:-0}" = "1" ]; then
    return 0
  fi
  if gentoo_visible www-client/firefox-bin; then
    printf '%s\n' www-client/firefox-bin
  else
    printf '%s\n' www-client/firefox
  fi
}

gentoo_emerge(){
  if [ "${DWL_NONINTERACTIVE:-0}" = "1" ]; then
    _ge_ask=--ask=n
  else
    _ge_ask=--ask
  fi
  # No se ejecuta la transaccion real si la simulacion falla. En modo
  # interactivo emerge pide confirmacion antes de aplicar los cambios.
  sudo emerge "$_ge_ask" --verbose --update --deep --newuse --pretend "$@" >>"${WLR_LOG:-/tmp/dwl-gentoo-emerge.log}" 2>&1 || return 1
  sudo emerge "$_ge_ask" --verbose --update --deep --newuse "$@"
}

# ---------- Gestion de paquetes de las familias sin systemd ----------
pacman_package_available(){
  pacman -Si "$1" >/dev/null 2>&1 || pacman -Q "$1" >/dev/null 2>&1
}

alpine_package_available(){
  apk info -e "$1" >/dev/null 2>&1 && return 0
  # -e limita la busqueda al nombre exacto; no se aceptan coincidencias parciales.
  apk search -e -q "$1" 2>/dev/null | grep -q .
}

alpine_install_packages(){
  [ -n "${ALPINE_OK:-}" ] || return 0
  # shellcheck disable=SC2086
  if ! sudo apk add --no-cache $ALPINE_OK; then
    warn "apk no pudo instalar todo junto; se reintenta paquete por paquete"
    for _api_p in $ALPINE_OK; do
      # No ocultamos la salida del reintento: el error real debe ser visible.
      sudo apk add --no-cache "$_api_p" || warn "No se pudo instalar: $_api_p"
    done
  fi
}

slackware_package_available(){
  command -v slackpkg >/dev/null 2>&1 || return 1
  # slackpkg search imprime "[ estado ] - nombre-version-arquitectura-build".
  # Analizamos esas lineas, no descripciones ni coincidencias parciales.
  slackpkg search "$1" 2>/dev/null | awk -v prefix="$1-" '
    {
      line=$0
      sub(/^[[:space:]]*\[[^]]*\][[:space:]]*-[[:space:]]*/, "", line)
      if (index(line, prefix) == 1) found=1
    }
    END { exit !found }
  '
}

# Comprueba solamente lo que ya esta instalado. No consulta el repositorio:
# asi un paquete local instalado con installpkg tambien cuenta como presente.
slackware_package_present(){
  _swpp_name=$1
  case "$_swpp_name" in
    gcc) command -v gcc >/dev/null 2>&1 ;;
    make) command -v make >/dev/null 2>&1 ;;
    patch) command -v patch >/dev/null 2>&1 ;;
    perl) command -v perl >/dev/null 2>&1 ;;
    git) command -v git >/dev/null 2>&1 ;;
    curl) command -v curl >/dev/null 2>&1 ;;
    unzip) command -v unzip >/dev/null 2>&1 ;;
    pkgconf|pkg-config) command -v pkg-config >/dev/null 2>&1 || command -v pkgconf >/dev/null 2>&1 ;;
    procps|procps-ng) command -v ps >/dev/null 2>&1 ;;
    pciutils) command -v lspci >/dev/null 2>&1 ;;
    fontconfig) pkg-config --exists fontconfig >/dev/null 2>&1 || command -v fc-list >/dev/null 2>&1 ;;
    wayland) pkg-config --exists wayland-client >/dev/null 2>&1 ;;
    wayland-protocols) pkg-config --exists wayland-protocols >/dev/null 2>&1 ;;
    libxkbcommon) pkg-config --exists xkbcommon >/dev/null 2>&1 ;;
    libinput) pkg-config --exists libinput >/dev/null 2>&1 ;;
    libseat) pkg-config --exists libseat >/dev/null 2>&1 || command -v seatd >/dev/null 2>&1 ;;
    mesa) pkg-config --exists gl >/dev/null 2>&1 || pkg-config --exists gl-api >/dev/null 2>&1 ;;
    libdrm) pkg-config --exists libdrm >/dev/null 2>&1 ;;
    pango) pkg-config --exists pango >/dev/null 2>&1 ;;
    cairo) pkg-config --exists cairo >/dev/null 2>&1 ;;
    pixman) pkg-config --exists pixman-1 >/dev/null 2>&1 ;;
    dbus) command -v dbus-daemon >/dev/null 2>&1 || pkg-config --exists dbus-1 >/dev/null 2>&1 ;;
    seatd) native_command seatd >/dev/null 2>&1 ;;
    elogind) native_command elogind >/dev/null 2>&1 ;;
    pipewire) command -v pipewire >/dev/null 2>&1 || pkg-config --exists libpipewire-0.3 >/dev/null 2>&1 ;;
    wireplumber) command -v wireplumber >/dev/null 2>&1 ;;
    chrony) command -v chronyd >/dev/null 2>&1 || command -v chrony >/dev/null 2>&1 ;;
    greetd) command -v greetd >/dev/null 2>&1 ;;
    tuigreet|agreety) command -v tuigreet >/dev/null 2>&1 || command -v agreety >/dev/null 2>&1 ;;
    firefox|mozilla-firefox) command -v firefox >/dev/null 2>&1 || command -v mozilla-firefox >/dev/null 2>&1 ;;
    *) return 1 ;;
  esac
}

# Devuelve el primer paquete ya instalado; si ninguno lo esta, el primero que
# slackpkg ofrece. Sirve para pkgconf/pkg-config y firefox/mozilla-firefox.
slackware_pick_package(){
  for _swpk_p in "$@"; do
    if slackware_package_present "$_swpk_p"; then
      printf '%s\n' "$_swpk_p"
      return 0
    fi
  done
  for _swpk_p in "$@"; do
    if slackware_package_available "$_swpk_p"; then
      printf '%s\n' "$_swpk_p"
      return 0
    fi
  done
  return 1
}

# Resuelve los nombres que no coinciden entre pkgtools y los paquetes nativos.
# En particular, seatd proporciona libseat en Slackware.
slackware_required_package_choice(){
  case "${1:-}" in
    pkgconf) slackware_pick_package pkgconf pkg-config ;;
    procps) slackware_pick_package procps procps-ng ;;
    libseat) slackware_pick_package libseat seatd ;;
    *) printf '%s\n' "$1" ;;
  esac
}

slackware_install_local_packages(){
  _swlp_failed=0
  for _swlp_p in ${DWL_SLACKWARE_PACKAGES:-}; do
    if [ ! -f "$_swlp_p" ]; then
      warn "Paquete local no existe: $_swlp_p"
      _swlp_failed=1
      continue
    fi
    _swlp_tool="$(native_command installpkg 2>/dev/null)" || _swlp_tool=""
    if [ -z "$_swlp_tool" ]; then
      warn "Falta installpkg para el paquete local: $_swlp_p"
      _swlp_failed=1
      continue
    fi
    if ! sudo "$_swlp_tool" "$_swlp_p"; then
      warn "No se pudo instalar el paquete local: $_swlp_p"
      _swlp_failed=1
    fi
  done
  [ "$_swlp_failed" -eq 0 ]
}

# mode=required detiene la instalacion si falta un paquete necesario; mode=optional
# solo avisa. installpkg se usa exclusivamente para archivos locales suministrados.
slackware_install_packages(){
  _swp_list=$1
  _swp_mode=${2:-required}
  _swp_failed=""
  _swp_missing=""
  for _swp_p in $_swp_list; do
    if slackware_package_present "$_swp_p"; then
      continue
    fi
    if ! slackware_package_available "$_swp_p"; then
      _swp_missing="$_swp_missing $_swp_p"
      continue
    fi
    if ! sudo slackpkg install "$_swp_p"; then
      _swp_failed="$_swp_failed $_swp_p"
    fi
  done
  if [ -n "$_swp_missing" ]; then
    if [ "$_swp_mode" = "required" ]; then
      warn "Paquetes nativos necesarios no disponibles:$_swp_missing. Instala los .txz correspondientes y repeti con DWL_SLACKWARE_PACKAGES."
      return 1
    fi
    warn "Paquetes opcionales no disponibles:$_swp_missing"
  fi
  if [ -n "$_swp_failed" ]; then
    if [ "$_swp_mode" = "required" ]; then
      warn "slackpkg no pudo instalar:$_swp_failed"
      return 1
    fi
    warn "No se pudo instalar con slackpkg:$_swp_failed"
  fi
  return 0
}

native_configure_keymap(){
  case "$INIT_SYS" in
    openrc)
      _nck_file="$DWL_NATIVE_ETC/conf.d/keymaps"
      sudo mkdir -p "$DWL_NATIVE_ETC/conf.d" || return 1
      if grep -q '^[[:space:]]*keymap[[:space:]]*=' "$_nck_file" 2>/dev/null; then
        sudo sed -i "s|^[[:space:]]*keymap[[:space:]]*=.*|keymap=\"$KB_CONSOLE\"|" "$_nck_file"
      elif grep -q '^[[:space:]]*KEYMAP[[:space:]]*=' "$_nck_file" 2>/dev/null; then
        sudo sed -i "s|^[[:space:]]*KEYMAP[[:space:]]*=.*|keymap=\"$KB_CONSOLE\"|" "$_nck_file"
      else
        printf '\nkeymap="%s"\n' "$KB_CONSOLE" | sudo tee -a "$_nck_file" >/dev/null
      fi
      ;;
    slackware)
      _nck_file="$DWL_NATIVE_ETC/rc.d/rc.keymap"
      if [ -f "$_nck_file" ] && grep -q 'loadkeys' "$_nck_file" 2>/dev/null; then
        sudo sed -i "s|loadkeys .*|loadkeys $KB_CONSOLE|" "$_nck_file"
      elif [ -f "$_nck_file" ]; then
        printf '\nloadkeys %s\n' "$KB_CONSOLE" | sudo tee -a "$_nck_file" >/dev/null
      else
        printf '#!/bin/sh\nloadkeys %s\n' "$KB_CONSOLE" | sudo tee "$_nck_file" >/dev/null
        sudo chmod 755 "$_nck_file"
      fi
      ;;
    *)
      _nck_file="$DWL_NATIVE_ETC/vconsole.conf"
      if grep -q '^KEYMAP=' "$_nck_file" 2>/dev/null; then
        sudo sed -i "s|^KEYMAP=.*|KEYMAP=$KB_CONSOLE|" "$_nck_file"
      else
        printf 'KEYMAP=%s\n' "$KB_CONSOLE" | sudo tee -a "$_nck_file" >/dev/null
      fi
      ;;
  esac
  sudo loadkeys "$KB_CONSOLE" 2>/dev/null || true
}

if [ "$FAMILIA" = "void" ]; then
  hdr "PAQUETES - VOID LINUX"
  # ==================== VOID LINUX ====================
  # --- Repositorios extra: nonfree (NVIDIA/Steam) y multilib (32 bits) ---
  # OJO: multilib solo existe en x86_64 con glibc. En musl/aarch64/i686
  # esos paquetes no existen y XBPS fallaria, asi que se comprueba antes.
  if [ "$(uname -m)" = "x86_64" ] && ldd --version 2>/dev/null | grep -qi glibc; then
    info "Activando repositorios nonfree y multilib..."
    sudo xbps-install -Sy void-repo-nonfree void-repo-multilib void-repo-multilib-nonfree \
      || warn "No se pudieron activar los repos extra (continuo sin ellos)"
  else
    info "Sistema sin multilib (musl/aarch64/i686): se instala sin repos extra"
  fi

  # --- wlroots 0.20.x: la de los repos si existe, si no se compila desde fuente ---
  # xbps desactualizado aborta las instalaciones: primero se actualiza xbps solo
  sudo xbps-install -Sy xbps >/dev/null 2>&1 || warn "No se pudo actualizar xbps (continuo)"
  sudo xbps-install -S >/dev/null 2>&1 || warn "No se pudo sincronizar el indice de xbps"
  if wlr_repo_check; then
    WLR_MODO=repo
    ok "wlroots $WLR_REPO_VER en los repos (dwl lo usara)"
    VOID_WLR="wlroots$WLR_SERIE-devel"
    VOID_BUILD=""
  else
    WLR_MODO=fuente
    warn "Tus repositorios no traen wlroots $WLR_SERIE.x: se compilara la $WLR_SERIE.x mas reciente desde fuente. Tarda varios minutos."
    VOID_WLR=""
    # Dependencias de compilacion: las de la plantilla oficial de wlroots0.20 en void-packages
    VOID_BUILD="meson ninja pkg-config libxml2-devel wayland-devel glslang hwids lcms2-devel libgbm-devel libglvnd-devel libseat-devel eudev-libudev-devel libdrm-devel libinput-devel libxkbcommon-devel pixman-devel wayland-protocols vulkan-loader-devel xcb-util-errors-devel xcb-util-wm-devel xcb-util-renderutil-devel libdisplay-info-devel libliftoff-devel libxcb-devel xcb-util-cursor-devel xcb-util-devel xcb-util-image-devel xcb-util-keysyms-devel xcb-util-xrm-devel xorg-server-xwayland"
  fi
  info "Instalando paquetes base para Void Linux..."
  # shellcheck disable=SC2086
  VOID_PKGS="base-devel git libinput-devel wayland-devel wayland-protocols libxkbcommon-devel $VOID_WLR $VOID_BUILD libseat-devel seatd xorg-server-xwayland mesa-dri libdrm-devel pango-devel cairo-devel pixman-devel libgudev-devel fcft-devel tllist foot wmenu fastfetch pipewire wireplumber alsa-pipewire swaybg swaylock grim slurp wl-clipboard brightnessctl curl procps-ng nano nerd-fonts lf mpv zathura zathura-pdf-poppler xdg-utils imv chrony firefox btop cowsay dbus pciutils greetd tuigreet turnstile"
  if [ "$DWL_SKIP_FIREFOX" = "1" ]; then
    VOID_PKGS="$(dwl_filter_packages "$VOID_PKGS" firefox)"
    info "Firefox omitido en Void"
  fi
  if [ "$DWL_SKIP_NERD_FONTS" = "1" ]; then
    VOID_PKGS="$(dwl_filter_packages "$VOID_PKGS" nerd-fonts)"
    info "Nerd Fonts omitida en Void"
  fi
  # shellcheck disable=SC2086
  sudo xbps-install -Sy $VOID_PKGS || for p in $VOID_PKGS; do sudo xbps-install -Sy "$p" >/dev/null 2>&1 || warn "No se pudo instalar: $p"; done
  GREETER_USER="greetd"
  SEAT_GROUP="_seatd"

  # ---------- FIX 3: kernel DINAMICO ----------
  echo
  info "--- Actualizacion de kernel ---"
  info "Kernel actual: $(uname -r)"
  if confirm "Buscar e instalar el kernel mas reciente de los repos?"; then
    info "Sincronizando indice de paquetes..."
    sudo xbps-install -S >/dev/null 2>&1
    LATEST_KERN="$(xbps-query -Rs linux 2>/dev/null | grep -oE 'linux[0-9]+\.[0-9]+-' | tr -d '-' | sort -Vu | tail -n1)"
    CURRENT_SERIES="linux$(uname -r | cut -d. -f1,2)"
    if [ -n "$LATEST_KERN" ] && [ "$LATEST_KERN" != "$CURRENT_SERIES" ]; then
      info "Disponible: $LATEST_KERN (tienes: $CURRENT_SERIES)"
      if sudo xbps-install -y "$LATEST_KERN" "${LATEST_KERN}-headers"; then
        ok "Kernel $LATEST_KERN instalado, se activa al reiniciar"
      else
        warn "No se pudo instalar $LATEST_KERN; se mantiene $(uname -r)"
      fi
    elif [ -n "$LATEST_KERN" ]; then
      ok "Ya tienes la serie mas reciente ($CURRENT_SERIES)"
    else
      warn "xbps-query no devolvio kernels; se mantiene $(uname -r)"
    fi
  fi

  # ---------- FIX 4: servicios base de runit ----------
  echo
  info "Habilitando servicios base (dbus, seatd, turnstiled)..."
  for SVC in dbus seatd turnstiled; do
    if [ -d "/etc/sv/$SVC" ]; then
      sudo rm -f "/etc/sv/$SVC/down" "/var/service/$SVC/down"
      sudo ln -sfn "/etc/sv/$SVC" /var/service/
      sudo sv start "$SVC" >/dev/null 2>&1
      ok "Servicio habilitado: $SVC"
    else
      warn "No existe /etc/sv/$SVC (revisa que el paquete este instalado)"
    fi
  done

  # Keymap de consola
  if grep -q '^KEYMAP=' /etc/rc.conf 2>/dev/null; then
    sudo sed -i "s|^.*KEYMAP=.*|KEYMAP=\"$KB_CONSOLE\"|" /etc/rc.conf
  else
    echo "KEYMAP=\"$KB_CONSOLE\"" | sudo tee -a /etc/rc.conf >/dev/null
  fi
  sudo loadkeys "$KB_CONSOLE" 2>/dev/null || true

elif [ "$FAMILIA" = "fedora" ]; then
  hdr "PAQUETES - FEDORA"
  # ==================== FEDORA (dnf + systemd) ====================
  # Nombres comprobados en los indices de Fedora 43 y 44 (base y updates):
  # fcft-devel y tllist-devel son los que pide dwlb; greetd y tuigreet estan
  # en los repos oficiales. wlroots-devel 0.20 solo viene en Fedora 44 (updates,
  # 0.20.2); en Fedora 43 solo hay 0.19, asi que se compila (WLR_MODO=fuente).
  # 'lf' no se encontro en la web de Fedora: si no esta, se avisa abajo.
  info "Instalando paquetes para Fedora..."
  FEDORA_PKGS="gcc make pkgconf-pkg-config git curl unzip fontconfig procps-ng nano pciutils patch perl-interpreter
    wayland-devel wayland-protocols-devel libxkbcommon-devel libinput-devel libseat-devel seatd
    xorg-x11-server-Xwayland mesa-dri-drivers libdrm-devel pango-devel cairo-devel pixman-devel
    libgudev-devel fcft-devel tllist-devel
    foot wmenu fastfetch pipewire wireplumber pipewire-alsa pipewire-pulseaudio
    swaybg swaylock grim slurp wl-clipboard brightnessctl lf mpv zathura zathura-pdf-poppler
    xdg-utils imv chrony firefox btop cowsay dbus-daemon
    greetd greetd-selinux tuigreet jetbrains-mono-fonts"
  # Sin esto, dnf puede leer una cache vieja y no ver la 0.20.2 de updates
  sudo dnf -q makecache >/dev/null 2>&1 || warn "dnf makecache reporto errores (revisa la red)"
  if wlr_repo_check; then
    WLR_MODO=repo
    ok "wlroots $WLR_REPO_VER en tus repositorios (dwl lo usara)"
    FEDORA_PKGS="$FEDORA_PKGS wlroots-devel"
  else
    WLR_MODO=fuente
    warn "Tus repositorios no traen wlroots $WLR_SERIE.x (Fedora 43 trae 0.19): se compilara la $WLR_SERIE.x mas reciente desde fuente. Tarda varios minutos."
    # Dependencias de compilacion (nombres comprobados en el indice de Fedora 43/44)
    FEDORA_PKGS="$FEDORA_PKGS meson ninja-build libffi-devel expat-devel libxml2-devel systemd-devel libglvnd-devel mesa-libEGL-devel mesa-libgbm-devel vulkan-loader-devel vulkan-headers libxcb-devel xcb-util-wm-devel xcb-util-renderutil-devel xcb-util-image-devel xcb-util-errors-devel xcb-util-cursor-devel xcb-util-keysyms-devel xcb-util-devel xcb-util-xrm-devel libdisplay-info-devel libliftoff-devel hwdata libinput-devel libseat-devel libpciaccess-devel bison flex wayland-devel wayland-protocols-devel libxkbcommon-devel libdrm-devel pixman-devel glslang lcms2-devel"
  fi
  if [ "$DWL_SKIP_FIREFOX" = "1" ]; then
    FEDORA_PKGS="$(dwl_filter_packages "$FEDORA_PKGS" firefox)"
    info "Firefox omitido en Fedora/Nobara"
  fi
  # --skip-unavailable: un paquete que no existe en tu version no tumba la instalacion
  # shellcheck disable=SC2086
  sudo dnf install -y --skip-unavailable $FEDORA_PKGS || warn "dnf reporto errores (revisa la salida de arriba)"
  if [ "$WLR_MODO" = repo ]; then
    rpm -q wlroots-devel >/dev/null 2>&1 || err "wlroots-devel no se instalo: dwl no puede compilarse sin el."
  fi
  for p in greetd tuigreet fcft-devel tllist-devel lf; do
    rpm -q "$p" >/dev/null 2>&1 || warn "No se instalo: $p (instalalo a mano o desde un COPR)"
  done

  nerd_font_github

  sudo systemctl enable --now seatd.service 2>/dev/null || true
  sudo systemctl enable --now dbus.service 2>/dev/null || true
  GREETER_USER="greeter"
  SEAT_GROUP="seat"

  # Keymap de consola
  if grep -q '^KEYMAP=' /etc/vconsole.conf 2>/dev/null; then
    sudo sed -i "s|^KEYMAP=.*|KEYMAP=$KB_CONSOLE|" /etc/vconsole.conf
  else
    echo "KEYMAP=$KB_CONSOLE" | sudo tee -a /etc/vconsole.conf >/dev/null
  fi
  sudo loadkeys "$KB_CONSOLE" 2>/dev/null || true

elif [ "$FAMILIA" = "debian" ] || [ "$FAMILIA" = "devuan" ]; then
  hdr "PAQUETES - DEBIAN / UBUNTU / DEVUAN"
  # ==================== DEBIAN Y DERIVADAS (apt + init nativo) ====================
  # Nombres comprobados en los indices de Debian forky/sid y Ubuntu 26.10 (stonking).
  # libwlroots-0.20-dev lo trae el repo solo en algunas versiones: se decide abajo
  # (wlr_repo_check). Si no esta, las dependencias de compilacion salen del
  # Build-Depends oficial del paquete wlroots de Debian sid.
  # Firefox: Debian lo da como firefox-esr; Ubuntu solo como snap.
  # seatd de Debian arranca con 'seatd -g video': el grupo de acceso es 'video'.
  # greetd corre como usuario _greetd (lo crea el propio paquete).
  if [ "$FAMILIA" = "devuan" ]; then
    info "Instalando paquetes para Devuan con APT/dpkg (init: $INIT_SYS)..."
    # console-setup permite usar /etc/default/keyboard con setupcon sin systemd.
    # Estas utilidades standalone satisfacen sysusers/tmpfiles sin instalar
    # el daemon systemd; apt_disponible las omite en releases que no las traen.
    DEB_PKGS="console-setup lsb-base dbus systemd-standalone-sysusers systemd-standalone-tmpfiles"
  else
    info "Instalando paquetes para Debian/Ubuntu..."
    DEB_PKGS=""
  fi
  DEB_PKGS="$DEB_PKGS build-essential git pkgconf patch perl curl unzip fontconfig procps nano pciutils
    libwayland-dev wayland-protocols libxkbcommon-dev libinput-dev libseat-dev seatd
    xwayland libgl1-mesa-dri libdrm-dev libpango1.0-dev libcairo2-dev libpixman-1-dev
    libgudev-1.0-dev libfcft-dev libtllist-dev
    foot wmenu fastfetch pipewire pipewire-bin wireplumber pipewire-alsa pipewire-pulse
    swaybg swaylock grim slurp wl-clipboard brightnessctl lf mpv zathura zathura-pdf-poppler
    xdg-utils imv chrony firefox-esr btop cowsay dbus-daemon
    greetd tuigreet fonts-jetbrains-mono"
  if [ "$DWL_SKIP_FIREFOX" = "1" ]; then
    DEB_PKGS="$(dwl_filter_packages "$DEB_PKGS" firefox firefox-esr)"
    info "Firefox omitido en Debian/Ubuntu/Devuan"
  fi
  if [ "$FAMILIA" = "devuan" ]; then
    # El paquete Devuan/Debian libwlroots-0.20-dev declara una dependencia
    # dura en libsystemd-dev. No lo instalamos: compilamos wlroots con las
    # dependencias de desarrollo que no introduzcan systemd.
    WLR_MODO=fuente
    warn "Devuan: el paquete wlroots-dev requiere libsystemd-dev; se compilara wlroots desde fuente sin esa dependencia."
  elif wlr_repo_check; then
    WLR_MODO=repo
    ok "wlroots $WLR_REPO_VER en tus repositorios (dwl lo usara)"
    DEB_PKGS="$DEB_PKGS libwlroots-$WLR_SERIE-dev"
  else
    WLR_MODO=fuente
    warn "Tus repositorios no traen wlroots $WLR_SERIE.x: se compilara la $WLR_SERIE.x mas reciente desde fuente. Tarda varios minutos."
  fi
  if [ "$WLR_MODO" = "fuente" ]; then
    # Build-Depends de wlroots (Debian sid) + lo que piden wayland, libdrm,
    # pixman y xkbcommon. Devuan no añade libsystemd-dev.
    DEB_PKGS="$DEB_PKGS meson ninja-build pkgconf libffi-dev libexpat1-dev libxml2-dev libudev-dev libcap-dev libegl-dev libegl1-mesa-dev libgbm-dev libgles2-mesa-dev libvulkan-dev libcairo2-dev libpng-dev liblcms2-dev glslang-tools hwdata libdisplay-info-dev libliftoff-dev libinput-dev libseat-dev libpciaccess-dev bison flex libx11-xcb-dev libxcb1-dev libxcb-composite0-dev libxcb-dri3-dev libxcb-errors-dev libxcb-ewmh-dev libxcb-icccm4-dev libxcb-image0-dev libxcb-present-dev libxcb-render-util0-dev libxcb-render0-dev libxcb-res0-dev libxcb-shm0-dev libxcb-xfixes0-dev libxcb-xinput-dev libxkbcommon-dev libwayland-dev xwayland"
    if [ "$FAMILIA" != "devuan" ]; then DEB_PKGS="$DEB_PKGS libsystemd-dev"; fi
  fi
  # Solo se piden los paquetes con candidato instalable en tu version (apt_disponible)
  DEB_OK=""; DEB_NO=""
  for p in $DEB_PKGS; do
    if apt_disponible "$p"; then DEB_OK="$DEB_OK $p"; else DEB_NO="$DEB_NO $p"; fi
  done
  [ -n "$DEB_NO" ] && warn "No estan en los repos de tu version, se omiten:$DEB_NO"
  # greetd y pipewire aceptan systemd o las utilidades standalone como
  # alternativas. Instalar primero las standalone evita que el resolvedor elija
  # el daemon systemd simplemente porque aparece como primera alternativa.
  if [ "$FAMILIA" = "devuan" ] && [ "$USE_GREETD" = 1 ]; then
    DEB_HELPERS=""
    for p in systemd-standalone-sysusers systemd-standalone-tmpfiles; do
      case " $DEB_OK " in *" $p "*) DEB_HELPERS="${DEB_HELPERS:+$DEB_HELPERS }$p" ;; esac
    done
    if [ -n "$DEB_HELPERS" ]; then
      # shellcheck disable=SC2086
      devuan_apt_install $APT_LOCK install -y $DEB_HELPERS >/dev/null 2>&1 || \
        warn "No se pudieron instalar las utilidades standalone; se revisara la transaccion de greetd"
    fi
  fi
  # 1º intento: todo junto (rapido). Si falla: uno a uno (robusto), como en Arch.
  # shellcheck disable=SC2086
  if ! devuan_apt_install $APT_LOCK install -y $DEB_OK; then
    warn "apt no pudo instalar todo junto: reintento uno a uno"
    for p in $DEB_OK; do
      # shellcheck disable=SC2086
      devuan_apt_install $APT_LOCK install -y "$p" >/dev/null 2>&1 || warn "No se pudo instalar: $p"
    done
  fi
  if [ "$WLR_MODO" = repo ]; then
    dpkg -s "libwlroots-$WLR_SERIE-dev" >/dev/null 2>&1 || err "libwlroots-$WLR_SERIE-dev no se instalo: dwl no puede compilarse sin el."
  fi
  for p in greetd tuigreet libfcft-dev libtllist-dev; do
    dpkg -s "$p" >/dev/null 2>&1 || warn "No se instalo: $p"
  done

  # Firefox: si apt no lo trae (Ubuntu), se instala como snap. Al omitirlo no
  # se consulta ni se instala snap, y un Firefox existente no se desinstala.
  if [ "$DWL_SKIP_FIREFOX" = "1" ]; then
    info "Firefox omitido; no se instalara y Super+B usara otro navegador disponible"
  else
    case " $DEB_OK " in
      *" firefox-esr "*) ;;
      *) if command -v snap >/dev/null 2>&1; then
           if snap list firefox >/dev/null 2>&1; then ok "Firefox (snap) ya instalado"
           else info "Instalando Firefox como snap..."
                sudo snap install firefox >/dev/null 2>&1 || warn "No se pudo instalar Firefox (snap): Super+B usara otro navegador o wmenu"
           fi
         else
           warn "Sin Firefox en apt ni snap: instalalo a mano o Super+B usara otro navegador"
         fi ;;
    esac
  fi

  nerd_font_github

  if [ "$FAMILIA" = "devuan" ]; then
    devuan_enable_base_services
  else
    sudo systemctl enable --now seatd.service 2>/dev/null || true
    sudo systemctl enable --now dbus.service 2>/dev/null || true
  fi
  GREETER_USER="_greetd"
  SEAT_GROUP="video"

  if [ "$FAMILIA" = "devuan" ]; then
    # XKB en /etc/default/keyboard; setupcon aplica la consola sin systemd.
    devuan_configure_keyboard || warn "No se pudo guardar todo el keymap de Devuan"
  else
    # Keymap de consola (systemd lee /etc/vconsole.conf)
    if grep -q '^KEYMAP=' /etc/vconsole.conf 2>/dev/null; then
      sudo sed -i "s|^KEYMAP=.*|KEYMAP=$KB_CONSOLE|" /etc/vconsole.conf
    else
      echo "KEYMAP=$KB_CONSOLE" | sudo tee -a /etc/vconsole.conf >/dev/null
    fi
  fi
  # setupcon ya aplica el keymap en Devuan; loadkeys lo sobrescribiria.
  [ "$FAMILIA" = "devuan" ] || sudo loadkeys "$KB_CONSOLE" 2>/dev/null || true

elif [ "$FAMILIA" = "gentoo" ]; then
  hdr "PAQUETES - GENTOO / FUNTOO"
  # ==================== GENTOO (Portage + OpenRC/systemd) ====================
  # No se añade GURU ni se cambian ACCEPT_KEYWORDS automaticamente: solo se
  # sincroniza GURU si ya esta habilitado. asi no se vuelca el sistema a testing.
  GENTOO_GURU=0
  if command -v eselect >/dev/null 2>&1; then
    eselect repository list 2>/dev/null | awk '
      $1 ~ /^\[[0-9]+\]$/ && $2 == "guru" {
        for (i = 3; i <= NF; i++) if ($i == "*") found = 1
      }
      END { exit(found ? 0 : 1) }
    ' && GENTOO_GURU=1
  fi
  if [ "$GENTOO_GURU" -eq 1 ]; then
    info "Sincronizando GURU (repositorio ya configurado)..."
    sudo emerge --sync guru >/dev/null 2>&1 || warn "No se pudo sincronizar GURU; se usara el indice existente"
  else
    info "GURU no esta habilitado; los paquetes exclusivo de GURU se omiten si no son visibles."
  fi

  # portageq best_visible respeta las keywords configuradas por el usuario.
  # has_version permite conservar un paquete instalado aunque ya este enmascarado.
  gentoo_visible(){
    _gv="$(portageq best_visible / "$1" 2>/dev/null)"
    [ -n "$_gv" ] && return 0
    portageq has_version / "$1" >/dev/null 2>&1
  }

  GENTOO_FIREFOX=$(gentoo_firefox_package)
  if [ "$DWL_SKIP_FIREFOX" = "1" ]; then
    info "Firefox omitido en Gentoo; no se seleccionara ningun paquete"
  else
    info "Navegador Gentoo: $GENTOO_FIREFOX"
  fi

  # Nombres comprobados contra el arbol oficial de Gentoo. Los paquetes
  # opcionales de GURU (lf y brightnessctl) se filtran igual que el resto.
  GENTOO_PKGS="dev-build/make sys-devel/gcc dev-util/pkgconf dev-build/meson dev-build/ninja
    dev-vcs/git app-arch/unzip net-misc/curl media-libs/fontconfig sys-process/procps
    app-editors/nano sys-apps/pciutils sys-devel/patch dev-lang/perl x11-misc/xdg-utils
    dev-libs/wayland dev-libs/wayland-protocols x11-libs/libxkbcommon dev-libs/libinput
    x11-base/xwayland media-libs/mesa x11-libs/libdrm x11-libs/pango x11-libs/cairo
    x11-libs/pixman dev-libs/libgudev media-libs/fcft dev-libs/tllist
    gui-terms/foot gui-apps/wmenu app-misc/fastfetch
    gui-apps/swaybg gui-apps/swaylock gui-apps/grim gui-apps/slurp gui-apps/wl-clipboard
    media-video/mpv app-text/zathura app-text/zathura-pdf-poppler media-gfx/imv
    net-misc/chrony $GENTOO_FIREFOX sys-process/btop games-misc/cowsay
    app-misc/lf app-misc/brightnessctl"

  # Dependencias adicionales para compilar wlroots si el slot 0.20 no esta
  # disponible. Con wlroots de Portage, emerge ya resuelve sus dependencias.
  GENTOO_WLR_BUILD="media-libs/libdisplay-info dev-libs/libliftoff sys-apps/hwdata
    media-libs/libglvnd media-libs/lcms virtual/libudev virtual/udev
    dev-util/wayland-scanner dev-libs/libffi dev-libs/expat dev-libs/libxml2
    sys-devel/bison sys-devel/flex x11-libs/libpciaccess
    dev-util/glslang media-libs/vulkan-loader dev-util/vulkan-headers
    x11-libs/libxcb x11-libs/xcb-util-wm x11-libs/xcb-util-renderutil
    x11-libs/xcb-util-image x11-libs/xcb-util-errors x11-libs/xcb-util-cursor
    x11-libs/xcb-util-keysyms x11-libs/xcb-util x11-libs/xcb-util-xrm"
  GENTOO_WLR=""
  if wlr_repo_check; then
    WLR_MODO=repo
    GENTOO_WLR="gui-libs/wlroots:$WLR_SERIE"
    ok "wlroots $WLR_REPO_VER disponible en Portage (slot $WLR_SERIE)"
  else
    WLR_MODO=fuente
    warn "Portage no trae wlroots $WLR_SERIE.x: se compilara la version mas reciente desde fuente."
    GENTOO_PKGS="$GENTOO_PKGS $GENTOO_WLR_BUILD"
  fi

  # Si el indice cambio durante la sincronizacion, no se fuerza un slot que ya
  # no es visible: se cae al camino de compilacion desde fuente.
  if [ "$WLR_MODO" = "repo" ] && ! gentoo_visible "$GENTOO_WLR"; then
    WLR_MODO=fuente
    GENTOO_WLR=""
    GENTOO_PKGS="$GENTOO_PKGS $GENTOO_WLR_BUILD"
    warn "El slot wlroots $WLR_SERIE ya no esta visible: se compilara desde fuente."
  fi

  # Estos paquetes son imprescindibles para el instalador o para el login
  # elegido. Los demás se omiten individualmente si no existen en tus repos.
  GENTOO_REQUIRED="sys-auth/seatd sys-apps/dbus media-video/pipewire media-video/wireplumber"
  [ "$USE_GREETD" = "1" ] && GENTOO_REQUIRED="$GENTOO_REQUIRED gui-libs/greetd gui-apps/tuigreet"
  [ "$WLR_MODO" = "repo" ] && GENTOO_REQUIRED="$GENTOO_REQUIRED $GENTOO_WLR"
  for p in $GENTOO_REQUIRED; do
    gentoo_visible "$p" || err "Portage no muestra el paquete obligatorio $p. Revisa los repositorios y ACCEPT_KEYWORDS."
  done

  GENTOO_OK=""; GENTOO_NO=""
  for p in $GENTOO_PKGS; do
    if gentoo_visible "$p"; then GENTOO_OK="$GENTOO_OK $p"; else GENTOO_NO="$GENTOO_NO $p"; fi
  done
  [ -n "$GENTOO_NO" ] && warn "Paquetes no visibles en Portage, se omiten:$GENTOO_NO"

  # seatd necesita USE=server para instalar el demonio y sus servicios.
  # Con OpenRC se usa elogind solo si ya esta instalado; no se instala testing
  # automaticamente. Sin logind, seatd sigue funcionando pero tuigreet no tendra
  # botones de apagado/reinicio mediante loginctl.
  if [ "$INIT_SYS" = "systemd" ]; then
    GENTOO_SEATD="sys-auth/seatd[server,systemd]"
    GENTOO_DBUS="sys-apps/dbus[systemd]"
    GENTOO_PIPEWIRE="media-video/pipewire[sound-server,pipewire-alsa,systemd]"
    GENTOO_WIREPLUMBER="media-video/wireplumber[systemd]"
  elif portageq has_version / sys-auth/elogind >/dev/null 2>&1; then
    GENTOO_SEATD="sys-auth/seatd[server,elogind]"
    GENTOO_DBUS="sys-apps/dbus[elogind]"
    GENTOO_PIPEWIRE="media-video/pipewire[sound-server,pipewire-alsa,elogind]"
    GENTOO_WIREPLUMBER="media-video/wireplumber[elogind]"
  else
    GENTOO_SEATD="sys-auth/seatd[server]"
    GENTOO_DBUS="sys-apps/dbus"
    GENTOO_PIPEWIRE="media-video/pipewire[sound-server,pipewire-alsa]"
    GENTOO_WIREPLUMBER="media-video/wireplumber"
    warn "No hay elogind instalado: seatd se instalara sin logind y tuigreet ira sin botones de power."
  fi
  GENTOO_INSTALL="$GENTOO_OK $GENTOO_SEATD $GENTOO_DBUS $GENTOO_PIPEWIRE $GENTOO_WIREPLUMBER"
  [ -n "$GENTOO_WLR" ] && GENTOO_INSTALL="$GENTOO_INSTALL $GENTOO_WLR"
  if [ "$USE_GREETD" = "1" ]; then
    GENTOO_INSTALL="$GENTOO_INSTALL gui-libs/greetd gui-apps/tuigreet"
  fi

  gentoo_write_use_flags || err "No se pudo configurar los USE flags de Gentoo en package.use"
  info "Instalando paquetes para Gentoo con Portage..."
  # gentoo_emerge hace primero --pretend y solo despues aplica la transaccion.
  # En modo interactivo --ask permite revisar los cambios antes de confirmar.
  # Noglob evita que los corchetes de los atoms con USE flags se expandan.
  set -f
  if ! gentoo_emerge $GENTOO_INSTALL; then
    warn "emerge no pudo instalar todo junto; se comprueba paquete por paquete"
    for p in $GENTOO_INSTALL; do
      gentoo_emerge "$p" || warn "No se pudo instalar: $p"
    done
  fi
  set +f

  # No se desactivan flags automaticamente para sortear un conflicto local:
  # hacerlo podria dejar PipeWire sin audio y configuracion contradictoria.
  if ! portageq has_version / 'media-video/pipewire[sound-server,pipewire-alsa]' >/dev/null 2>&1; then
    warn "No se pudo activar sound-server; revisa package.use y emerge --pretend media-video/pipewire"
  fi
  for c in pipewire wireplumber wpctl; do
    command -v "$c" >/dev/null 2>&1 || warn "Audio: falta '$c' despues de emerge"
  done

  for c in git make pkg-config gcc curl unzip fc-list meson ninja; do
    command -v "$c" >/dev/null 2>&1 || err "Falta '$c' despues de emerge. Revisa los errores de Portage."
  done
  if [ "$WLR_MODO" = "repo" ]; then
    pkg-config --exists "wlroots-$WLR_SERIE" 2>/dev/null \
      || err "Portage no instalo wlroots-$WLR_SERIE visible para pkg-config."
  fi
  if [ "$USE_GREETD" = "1" ]; then
    command -v greetd >/dev/null 2>&1 || err "greetd no se instalo; no se puede configurar el login."
    command -v tuigreet >/dev/null 2>&1 || err "tuigreet no se instalo; no se puede configurar el login."
  fi

  nerd_font_github

  # Servicios base: OpenRC y systemd se eligen por el init real, no por el
  # paquete de init que tenga instalado el sistema.
  if [ "$INIT_SYS" = "openrc" ]; then
    for SVC in dbus elogind seatd chronyd; do
      if [ -f "/etc/init.d/$SVC" ]; then
        sudo rc-update add "$SVC" default >/dev/null 2>&1 || warn "No se pudo habilitar $SVC en OpenRC"
        sudo rc-service "$SVC" start >/dev/null 2>&1 || warn "No se pudo iniciar $SVC con OpenRC"
        ok "Servicio OpenRC configurado: $SVC"
      elif [ "$SVC" = "dbus" ] || [ "$SVC" = "seatd" ]; then
        err "Falta /etc/init.d/$SVC: revisa los USE flags de $SVC en Portage."
      else
        warn "No existe el servicio OpenRC $SVC (opcional)"
      fi
    done
  else
    sudo systemctl enable --now dbus.service >/dev/null 2>&1 || true
    sudo systemctl enable --now seatd.service >/dev/null 2>&1 || true
    if [ -f /usr/lib/systemd/system/elogind.service ] || [ -f /lib/systemd/system/elogind.service ]; then
      sudo systemctl enable --now elogind.service >/dev/null 2>&1 || true
    fi
    sudo systemctl enable --now chronyd.service >/dev/null 2>&1 || sudo systemctl enable --now chrony.service >/dev/null 2>&1 || true
  fi

  GREETER_USER="greetd"
  SEAT_GROUP="seat"

  # Keymap de consola: OpenRC usa keymap= en /etc/conf.d/keymaps;
  # systemd usa KEYMAP= en /etc/vconsole.conf.
  if [ "$INIT_SYS" = "openrc" ]; then
    if grep -q '^[[:space:]]*keymap[[:space:]]*=' /etc/conf.d/keymaps 2>/dev/null; then
      sudo sed -i "s|^[[:space:]]*keymap[[:space:]]*=.*|keymap=\"$KB_CONSOLE\"|" /etc/conf.d/keymaps
    elif grep -q '^[[:space:]]*KEYMAP[[:space:]]*=' /etc/conf.d/keymaps 2>/dev/null; then
      sudo sed -i "s|^[[:space:]]*KEYMAP[[:space:]]*=.*|keymap=\"$KB_CONSOLE\"|" /etc/conf.d/keymaps
    else
      printf '\nkeymap="%s"\n' "$KB_CONSOLE" | sudo tee -a /etc/conf.d/keymaps >/dev/null
    fi
  else
    if grep -q '^KEYMAP=' /etc/vconsole.conf 2>/dev/null; then
      sudo sed -i "s|^KEYMAP=.*|KEYMAP=$KB_CONSOLE|" /etc/vconsole.conf
    else
      echo "KEYMAP=$KB_CONSOLE" | sudo tee -a /etc/vconsole.conf >/dev/null
    fi
  fi
  sudo loadkeys "$KB_CONSOLE" 2>/dev/null || true

elif [ "$FAMILIA" = "artix" ]; then
  hdr "PAQUETES - ARTIX ($INIT_SYS)"
  info "Instalando paquetes para Artix con pacman; init activo: $INIT_SYS"
  # Artix separa los scripts de servicio por init. Se instalan solo las
  # variantes del init real, nunca systemd ni otro supervisor alternativo.
  sudo pacman -Sy --noconfirm >/dev/null 2>&1 || warn "No se pudo actualizar el indice de pacman; se usara el existente"
  ARTIX_PKGS="base-devel git pkgconf patch perl curl unzip fontconfig procps-ng nano pciutils
    wayland wayland-protocols libxkbcommon libinput libseat xorg-xwayland mesa libdrm
    pango cairo pixman libgudev fcft tllist foot wmenu fastfetch pipewire wireplumber
    pipewire-alsa pipewire-pulse swaybg swaylock grim slurp wl-clipboard brightnessctl
    xdg-utils imv chrony btop cowsay dbus lf mpv zathura zathura-pdf-poppler"
  ARTIX_SESSION=seatd
  if pacman -Q elogind >/dev/null 2>&1 && ! pacman -Q seatd >/dev/null 2>&1; then
    ARTIX_SESSION=elogind
  elif ! pacman_package_available seatd && pacman_package_available elogind; then
    ARTIX_SESSION=elogind
  fi
  ARTIX_PKGS="$ARTIX_PKGS $ARTIX_SESSION"
  if [ "$USE_GREETD" = "1" ]; then
    ARTIX_PKGS="$ARTIX_PKGS greetd"
    if pacman_package_available greetd-tuigreet; then
      ARTIX_PKGS="$ARTIX_PKGS greetd-tuigreet"
    elif pacman_package_available tuigreet; then
      ARTIX_PKGS="$ARTIX_PKGS tuigreet"
    elif pacman_package_available greetd-agreety; then
      ARTIX_PKGS="$ARTIX_PKGS greetd-agreety"
    fi
  fi
  for _ap_svc in dbus "$ARTIX_SESSION" greetd; do
    [ "$_ap_svc" = "greetd" ] && [ "$USE_GREETD" != "1" ] && continue
    if pacman_package_available "$_ap_svc-$INIT_SYS"; then
      ARTIX_PKGS="$ARTIX_PKGS $_ap_svc-$INIT_SYS"
    fi
  done
  # No instalamos chrony y chronyd como dos servicios: dinit usa chronyd,
  # mientras que los otros init de Artix suelen publicar chrony.
  if pacman_package_available "chrony-$INIT_SYS"; then
    ARTIX_PKGS="$ARTIX_PKGS chrony-$INIT_SYS"
  elif pacman_package_available "chronyd-$INIT_SYS"; then
    ARTIX_PKGS="$ARTIX_PKGS chronyd-$INIT_SYS"
  fi
  if [ "$DWL_SKIP_FIREFOX" != "1" ]; then ARTIX_PKGS="$ARTIX_PKGS firefox"; fi
  if wlr_repo_check; then
    WLR_MODO=repo
    ARTIX_PKGS="$ARTIX_PKGS wlroots$WLR_SERIE"
    ok "wlroots $WLR_REPO_VER disponible en Artix"
  else
    WLR_MODO=fuente
    warn "Artix no tiene wlroots $WLR_SERIE.x visible; se compilara desde fuente"
    ARTIX_PKGS="$ARTIX_PKGS meson ninja gcc make libffi expat libxml2 libglvnd mesa vulkan-headers vulkan-icd-loader libxcb xcb-util-wm xcb-util-renderutil xcb-util-image xcb-util-errors xcb-util-cursor xcb-util-keysyms xcb-util-xrm libdisplay-info libliftoff hwdata libpciaccess bison flex glslang lcms2"
  fi
  ARTIX_OK=""; ARTIX_NO=""
  for _ap_p in $ARTIX_PKGS; do
    if pacman_package_available "$_ap_p"; then ARTIX_OK="$ARTIX_OK $_ap_p"; else ARTIX_NO="$ARTIX_NO $_ap_p"; fi
  done
  [ -n "$ARTIX_NO" ] && warn "Paquetes no disponibles en Artix, se omiten:$ARTIX_NO"
  if [ -n "$ARTIX_OK" ]; then
    # shellcheck disable=SC2086
    if ! sudo pacman -S --needed --noconfirm $ARTIX_OK; then
      warn "pacman no pudo instalar todo junto; se reintenta paquete por paquete"
      for _ap_p in $ARTIX_OK; do
        sudo pacman -S --needed --noconfirm "$_ap_p" || warn "No se pudo instalar: $_ap_p"
      done
    fi
  fi
  nerd_font_github
  native_configure_base_services
  GREETER_USER="greeter"
  SEAT_GROUP="seat"
  native_configure_keymap

elif [ "$FAMILIA" = "alpine" ]; then
  hdr "PAQUETES - ALPINE (OpenRC)"
  info "Instalando paquetes para Alpine con apk y servicios OpenRC"
  sudo apk update >/dev/null 2>&1 || warn "apk update reporto errores; se usara el indice existente"
  ALPINE_PKGS="build-base git pkgconf patch perl curl unzip fontconfig procps-ng nano pciutils
    wayland-dev wayland-protocols libxkbcommon-dev libinput-dev libseat-dev
    xwayland mesa-dev libdrm-dev pango-dev cairo-dev pixman-dev libgudev-dev fcft-dev tllist-dev
    foot wmenu fastfetch pipewire pipewire-alsa pipewire-pulse wireplumber
    swaybg swaylock grim slurp wl-clipboard brightnessctl xdg-utils imv chrony
    btop cowsay dbus lf mpv zathura zathura-pdf-poppler"
  ALPINE_SESSION=seatd
  if apk info -e elogind >/dev/null 2>&1 && ! apk info -e seatd >/dev/null 2>&1; then
    ALPINE_SESSION=elogind
  elif ! alpine_package_available seatd && alpine_package_available elogind; then
    ALPINE_SESSION=elogind
  fi
  ALPINE_PKGS="$ALPINE_PKGS $ALPINE_SESSION"
  if [ "$USE_GREETD" = "1" ]; then
    ALPINE_PKGS="$ALPINE_PKGS greetd greetd-agreety"
    if alpine_package_available greetd-tuigreet; then
      ALPINE_PKGS="$ALPINE_PKGS greetd-tuigreet"
    elif alpine_package_available tuigreet; then
      ALPINE_PKGS="$ALPINE_PKGS tuigreet"
    fi
  fi
  for _aal_svc in dbus "$ALPINE_SESSION" pipewire wireplumber greetd; do
    [ "$_aal_svc" = "greetd" ] && [ "$USE_GREETD" != "1" ] && continue
    if alpine_package_available "$_aal_svc-openrc"; then
      ALPINE_PKGS="$ALPINE_PKGS $_aal_svc-openrc"
    fi
  done
  if alpine_package_available chrony-openrc; then
    ALPINE_PKGS="$ALPINE_PKGS chrony-openrc"
  elif alpine_package_available chronyd-openrc; then
    ALPINE_PKGS="$ALPINE_PKGS chronyd-openrc"
  fi
  if [ "$DWL_SKIP_FIREFOX" != "1" ]; then ALPINE_PKGS="$ALPINE_PKGS firefox"; fi
  if wlr_repo_check; then
    WLR_MODO=repo
    ALPINE_PKGS="$ALPINE_PKGS $WLR_PKG"
    ok "wlroots $WLR_REPO_VER disponible en Alpine ($WLR_PKG)"
  else
    WLR_MODO=fuente
    warn "Alpine no tiene wlroots $WLR_SERIE.x visible; se compilara desde fuente"
    ALPINE_PKGS="$ALPINE_PKGS meson ninja libffi-dev expat-dev libxml2-dev libglvnd-dev vulkan-loader-dev libxcb-dev xcb-util-wm-dev xcb-util-renderutil-dev xcb-util-image-dev xcb-util-errors-dev xcb-util-cursor-dev xcb-util-keysyms-dev libdisplay-info-dev libliftoff-dev hwdata libpciaccess-dev bison flex glslang lcms2-dev"
  fi
  ALPINE_OK=""; ALPINE_NO=""
  for _aal_p in $ALPINE_PKGS; do
    if alpine_package_available "$_aal_p"; then ALPINE_OK="$ALPINE_OK $_aal_p"; else ALPINE_NO="$ALPINE_NO $_aal_p"; fi
  done
  [ -n "$ALPINE_NO" ] && warn "Paquetes no disponibles en Alpine, se omiten:$ALPINE_NO"
  alpine_install_packages
  nerd_font_github
  native_configure_base_services
  GREETER_USER="greeter"
  SEAT_GROUP="video"
  native_configure_keymap

elif [ "$FAMILIA" = "slackware" ]; then
  hdr "PAQUETES - SLACKWARE (pkgtools + rc.d)"
  info "Instalando paquetes con slackpkg/installpkg, sin reutilizar la lista de Arch"
  if command -v slackpkg >/dev/null 2>&1; then
    sudo slackpkg update >/dev/null 2>&1 || warn "slackpkg update reporto errores; se usara el indice existente"
  else
    warn "slackpkg no esta instalado; solo se aceptaran paquetes ya presentes o .txz locales"
  fi
  # Los paquetes locales se instalan primero para que los probes de abajo los
  # reconozcan. No se descarga codigo de terceros automaticamente.
  slackware_install_local_packages || err "No se pudieron instalar los paquetes locales de Slackware."

  # El paquete oficial seatd usa -Dlibseat-logind=elogind y no instala rc.*.
  # Por tanto el gestor de sesiones activo es elogind. Si libseat falta, se
  # selecciona seatd como proveedor de la biblioteca y se instala mas abajo,
  # sin crear ni iniciar un segundo daemon de sesiones.
  SLACKWARE_SESSION=elogind

  SLACKWARE_REQUIRED=""
  SLACKWARE_MISSING=""
  for _swr_name in gcc make pkgconf patch perl git curl unzip fontconfig procps pciutils \
    wayland wayland-protocols libxkbcommon libinput libseat mesa libdrm pango cairo pixman dbus; do
    _swr_choice="$(slackware_required_package_choice "$_swr_name" 2>/dev/null)" || _swr_choice=""
    if [ -z "$_swr_choice" ]; then
      SLACKWARE_MISSING="$SLACKWARE_MISSING $_swr_name"
      continue
    fi
    if slackware_package_present "$_swr_choice"; then
      continue
    fi
    if slackware_package_available "$_swr_choice"; then
      SLACKWARE_REQUIRED="$SLACKWARE_REQUIRED $_swr_choice"
    else
      SLACKWARE_MISSING="$SLACKWARE_MISSING $_swr_choice"
    fi
  done

  # Falta el gestor de sesiones seleccionado; no se instalan ambos a la vez.
  if ! slackware_package_present "$SLACKWARE_SESSION"; then
    if slackware_package_available "$SLACKWARE_SESSION"; then
      SLACKWARE_REQUIRED="$SLACKWARE_REQUIRED $SLACKWARE_SESSION"
    else
      SLACKWARE_MISSING="$SLACKWARE_MISSING $SLACKWARE_SESSION"
    fi
  fi

  if [ "$USE_GREETD" = "1" ]; then
    _swr_greet="$(slackware_pick_package greetd 2>/dev/null)" || _swr_greet=""
    if [ -z "$_swr_greet" ]; then
      SLACKWARE_MISSING="$SLACKWARE_MISSING greetd"
    elif ! slackware_package_present "$_swr_greet" && slackware_package_available "$_swr_greet"; then
      SLACKWARE_REQUIRED="$SLACKWARE_REQUIRED $_swr_greet"
    fi
    _swr_greeter="$(slackware_pick_package tuigreet agreety 2>/dev/null)" || _swr_greeter=""
    if [ -z "$_swr_greeter" ]; then
      SLACKWARE_MISSING="$SLACKWARE_MISSING tuigreet-o-agreety"
    elif ! slackware_package_present "$_swr_greeter" && slackware_package_available "$_swr_greeter"; then
      SLACKWARE_REQUIRED="$SLACKWARE_REQUIRED $_swr_greeter"
    fi
  fi
  if [ -n "$SLACKWARE_MISSING" ]; then
    err "Faltan paquetes nativos necesarios de Slackware:$SLACKWARE_MISSING. Instala sus .txz y repeti con DWL_SLACKWARE_PACKAGES; no se continuara con dependencias inventadas."
  fi
  slackware_install_packages "$SLACKWARE_REQUIRED" required || \
    err "No se pudieron instalar las dependencias nativas necesarias de Slackware."

  # Aplicaciones y audio opcionales: un nombre ausente no obliga a recompilar
  # todo el escritorio, pero queda visible en el aviso.
  SLACKWARE_OPTIONAL="chrony pipewire wireplumber foot wmenu fastfetch swaybg swaylock grim slurp wl-clipboard brightnessctl xdg-utils imv btop cowsay lf mpv zathura zathura-pdf-poppler"
  if [ "$DWL_SKIP_FIREFOX" != "1" ]; then
    _swo_browser="$(slackware_pick_package firefox mozilla-firefox 2>/dev/null)" || _swo_browser=""
    if [ -n "$_swo_browser" ]; then
      SLACKWARE_OPTIONAL="$SLACKWARE_OPTIONAL $_swo_browser"
    else
      warn "No se encontro Firefox/mozilla-firefox en Slackware; se omite el navegador opcional"
    fi
  fi
  slackware_install_packages "$SLACKWARE_OPTIONAL" optional || warn "Algunos paquetes opcionales de Slackware no se instalaron."

  for _swp_c in git make gcc; do
    command -v "$_swp_c" >/dev/null 2>&1 || err "Falta '$_swp_c' despues de instalar paquetes de Slackware. Instala el paquete nativo o suministra los .txz mediante DWL_SLACKWARE_PACKAGES."
  done
  if ! command -v pkg-config >/dev/null 2>&1 && ! command -v pkgconf >/dev/null 2>&1; then
    err "Falta pkg-config/pkgconf despues de instalar paquetes de Slackware."
  fi
  # build_wlroots_fuente compila las bibliotecas que falten; no se inventan
  # nombres de paquetes Arch para simular una resolucion de dependencias.
  WLR_MODO=fuente
  nerd_font_github
  native_configure_base_services
  GREETER_USER="greeter"
  SEAT_GROUP="video"
  native_configure_keymap

else
  hdr "PAQUETES - ARCH LINUX"
  # ==================== ARCH LINUX ====================
  info "Instalando paquetes para Arch Linux..."
  sudo pacman -Sy --noconfirm archlinux-keyring 2>/dev/null || true

  # Lista SIN wlroots: el nombre cambia cada serie (0.18 -> 0.19 -> 0.20...)
  ARCH_PKGS="base-devel git libinput wayland wayland-protocols libxkbcommon seatd xorg-xwayland mesa libdrm pango cairo pixman fcft tllist foot wmenu fastfetch pipewire wireplumber pipewire-alsa pipewire-pulse swaybg swaylock grim slurp wl-clipboard brightnessctl curl procps-ng nano ttf-jetbrains-mono-nerd ttf-nerd-fonts-symbols ttf-nerd-fonts-symbols-mono lf mpv zathura zathura-pdf-poppler xdg-utils imv chrony firefox btop cowsay dbus pciutils greetd greetd-tuigreet"

  if [ "$DWL_SKIP_FIREFOX" = "1" ]; then
    ARCH_PKGS="$(dwl_filter_packages "$ARCH_PKGS" firefox)"
    info "Firefox omitido en Arch"
  fi
  if [ "$DWL_SKIP_NERD_FONTS" = "1" ]; then
    ARCH_PKGS="$(dwl_filter_packages "$ARCH_PKGS" ttf-jetbrains-mono-nerd ttf-nerd-fonts-symbols ttf-nerd-fonts-symbols-mono)"
    info "Nerd Fonts omitida en Arch"
  fi

  # --- wlroots 0.20.x: la de los repos si existe, si no se compila desde fuente ---
  # (wlroots0.20 es el nombre del paquete de Arch en la serie 0.20; 0.19 y 0.18 no sirven a dwl)
  if wlr_repo_check; then
    WLR_MODO=repo
    ok "wlroots $WLR_REPO_VER en los repos (dwl lo usara)"
    ARCH_PKGS="$ARCH_PKGS wlroots$WLR_SERIE"
  else
    WLR_MODO=fuente
    warn "Tus repositorios no traen wlroots $WLR_SERIE.x: se compilara la $WLR_SERIE.x mas reciente desde fuente. Tarda varios minutos."
    # Dependencias de compilacion (nombres comprobados en el indice de Arch core/extra)
    ARCH_PKGS="$ARCH_PKGS meson ninja gcc make pkgconf git libffi expat libxml2 systemd-libs libglvnd mesa vulkan-headers vulkan-icd-loader libxcb xcb-util-wm xcb-util-renderutil xcb-util-image xcb-util-errors xcb-util-cursor xcb-util-keysyms xcb-util-xrm libdisplay-info libliftoff hwdata libinput seatd libpciaccess bison flex wayland wayland-protocols libxkbcommon libdrm pixman xorg-xwayland glslang lcms2"
  fi

  # --- FIX 14: un paquete que ya no existe NO tumba la instalacion ---
  PKG_OK=""; PKG_NO=""
  for p in $ARCH_PKGS; do
    if pacman -Si "$p" >/dev/null 2>&1 || pacman -Q "$p" >/dev/null 2>&1; then
      PKG_OK="$PKG_OK $p"
    else
      PKG_NO="$PKG_NO $p"
    fi
  done
  [ -n "$PKG_NO" ] && warn "No estan en los repos, se omiten:$PKG_NO"

  arch_install(){
    # 1º intento: todo junto (rapido). Si falla: uno a uno (robusto).
    # shellcheck disable=SC2086
    sudo pacman -Syu --needed --noconfirm $PKG_OK ||
    for p in $PKG_OK; do
      sudo pacman -S --needed --noconfirm "$p" >/dev/null 2>&1 || warn "No se pudo instalar: $p"
    done
  }
  if ! arch_install; then
    warn "Reintentando con mirrorlist regenerada..."
    sudo pacman -S --needed --noconfirm reflector 2>/dev/null || true
    sudo reflector --latest 20 --sort rate --save /etc/pacman.d/mirrorlist 2>/dev/null || true
    arch_install || true
  fi

  # --- Los que falten se intentan por AUR si hay helper ---
  if [ -n "$PKG_NO" ]; then
    for h in yay paru pikaur aura; do
      if command -v "$h" >/dev/null 2>&1; then
        info "Intentando por AUR con $h:$PKG_NO"
        # shellcheck disable=SC2086
        sudo -u "$REAL_USER" "$h" -S --needed --noconfirm $PKG_NO >/dev/null 2>&1 \
          || warn "El AUR fallo para:$PKG_NO"
        break
      fi
    done
  fi
  sudo systemctl enable --now seatd.service 2>/dev/null || true
  sudo systemctl enable --now dbus.service 2>/dev/null || true
  GREETER_USER="greeter"
  SEAT_GROUP="seat"

  # Keymap de consola
  if grep -q '^KEYMAP=' /etc/vconsole.conf 2>/dev/null; then
    sudo sed -i "s|^KEYMAP=.*|KEYMAP=$KB_CONSOLE|" /etc/vconsole.conf
  else
    echo "KEYMAP=$KB_CONSOLE" | sudo tee -a /etc/vconsole.conf >/dev/null
  fi
  sudo loadkeys "$KB_CONSOLE" 2>/dev/null || true
fi

# ---------- wlroots desde fuente (si los repos de la distro no traian 0.20.x) ----------
if [ "$WLR_MODO" = fuente ]; then
  echo
  WLR_TAG="$(wlr_ultima_tag)"
  info "Ultima wlroots $WLR_SERIE.x upstream: $WLR_TAG. Compilando (varios minutos; registro en $WLR_LOG)..."
  if build_wlroots_fuente "$WLR_TAG"; then
    ok "wlroots $WLR_TAG instalado en /usr/local (es el que usa dwl)"
  else
    tail -n 25 "$WLR_LOG" 2>/dev/null
    err "No se pudo compilar wlroots $WLR_TAG. Mira el registro completo en $WLR_LOG"
  fi
  # /usr/local no siempre esta en el camino de pkg-config de Gentoo y de otras
  # distros; se exporta tambien para la compilacion posterior de dwl y dwlb.
  PKG_CONFIG_PATH="/usr/local/lib/pkgconfig:/usr/local/lib64/pkgconfig:/usr/local/share/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
  export PKG_CONFIG_PATH
fi

# Validacion obligatoria antes de cualquier make de dwl o dwlb. No aceptamos
# wlroots generico, 0.19 u otras series aunque pkg-config las encuentre.
if ! check_wlr_pc; then
  err "Se requiere wlroots-$WLR_SERIE visible para pkg-config (serie $WLR_SERIE). No se compilara dwl ni dwlb con otra version."
fi
ok "pkg-config de wlroots compatible: $WLR_PC ($WLR_VERSION)"

# ---------- Permisos de usuario ----------
# add_groups USUARIO grupo...: solo añade los grupos que existen (usermod aborta si uno falta)
add_groups(){
  _u="$1"; shift; _gl=""
  for g in "$@"; do
    if getent group "$g" >/dev/null 2>&1; then _gl="${_gl:+$_gl,}$g"
    else warn "El grupo '$g' no existe: se omite"; fi
  done
  [ -n "$_gl" ] && sudo usermod -aG "$_gl" "$_u"
}
echo
info "Grupos de hardware para $REAL_USER: $SEAT_GROUP, video, input"
add_groups "$REAL_USER" "$SEAT_GROUP" video input
warn "Los grupos se aplican al reiniciar."

hdr "COMPILAR DWL"
# ---------- Compilar dwl ----------
echo
info "Compilando dwl..."
cd "$REAL_HOME" || err "No existe $REAL_HOME"
if [ ! -d dwl ]; then
  if ! clone_source_to_home dwl https://github.com/djpohly/dwl.git "$REAL_HOME/dwl"; then
    if ! clone_source_to_home dwl https://codeberg.org/dwl/dwl.git "$REAL_HOME/dwl"; then
      err "No se pudo descargar dwl desde GitHub o Codeberg. Revisa los permisos de $REAL_HOME y la conexión; no se compiló dwl."
    fi
  fi
fi
cd "$REAL_HOME/dwl" || err "No se pudo entrar en $REAL_HOME/dwl"
# Version fijada (1.0.35): dwl main en el commit que se verifico (anclas de config.def.h, dwl.c y config.mk).
DWL_COMMIT="01db8aea354fe38dea5d4db82285d7dd51b99385"
checkout_source_commit "$DWL_COMMIT" dwl || err "No se pudo fijar dwl en $DWL_COMMIT. No se compilara otra version."
ok "dwl fijado en $DWL_COMMIT"

# dwlb tambien se fija a un commit para que la barra no cambie de repente
# entre ejecuciones del instalador.
DWLB_COMMIT="48dbe00bdb98a1ae6a0e60558ce14503616aa759"
[ "$(stat -c %U . 2>/dev/null)" != "$REAL_USER" ] && sudo chown -R "$REAL_USER:$REAL_USER" .
rm -f config.h
cp config.def.h config.h

# ---------- Parcheo de config.h (FIX 16 + atajos del README) ----------
# Se parte SIEMPRE del config.def.h de la version clonada, y cada parche
# se verifica: si el ancla cambia en una version futura de dwl, avisa en
# vez de quedarse mudo (que es lo que pasaba con el layout, FIX 16).
apply_patch(){
  _d="$1"; _e="$2"
  _b="$(cksum < config.h)"
  sed -i "$_e" config.h 2>/dev/null
  _a="$(cksum < config.h)"
  if [ "$_b" != "$_a" ]; then ok "  config.h: $_d"; else warn "  config.h: NO aplicado -> $_d"; fi
}

info "Ajustando config.h de dwl..."
# 1) MODKEY: dwl trae Alt por defecto; aqui pasa a Super (la tecla Windows)
apply_patch "MODKEY Alt -> Super (LOGO)" \
  's/#define MODKEY WLR_MODIFIER_ALT/#define MODKEY WLR_MODIFIER_LOGO/'
# 2) Layout de teclado (FIX 16: dwl actual no trae '.layout = NULL,')
if grep -q '\.layout = NULL,' config.h; then
  apply_patch "layout $KB_LAYOUT" "s/\.layout = NULL,/.layout = \"$KB_LAYOUT\",/"
elif grep -q '\.options = NULL,' config.h; then
  apply_patch "layout $KB_LAYOUT" "s/\.options = NULL,/.options = NULL, .layout = \"$KB_LAYOUT\",/"
else
  warn "  config.h: no encontre donde poner el layout (se usa XKB_DEFAULT_LAYOUT)"
fi
# 3) Lanzador en Super+D (dwl trae Super+P)
apply_patch "lanzador Super+D" 's/XKB_KEY_p,\(.*\)menucmd/XKB_KEY_d,\1menucmd/'
# 3b) Lanzador mas legible: wmenu a 14 pt (por defecto 10)
apply_patch "lanzador wmenu 14 pt" \
  's/static const char \*menucmd\[\] = { "wmenu-run", NULL };/static const char *menucmd[] = { "wmenu-run", "-f", "monospace 14", NULL };/'
# 4) Terminal en Super+Enter (dwl trae Super+Shift+Enter)
apply_patch "terminal Super+Enter" \
  's/MODKEY|WLR_MODIFIER_SHIFT, XKB_KEY_Return,\(.*\)/MODKEY,                    XKB_KEY_Return,\1/'
# 5) Cerrar ventana con Super+Q (dwl trae Super+Shift+C)
apply_patch "cerrar Super+Q" \
  's/MODKEY|WLR_MODIFIER_SHIFT, XKB_KEY_c,\(.*\)killclient/MODKEY,                    XKB_KEY_q,\1killclient/'
# 6) Super+F = maximizar / restaurar (togglefullscreen, ver keys[] abajo).
#    Ya no se cambia el layout monocle: el atajo alterna con el mosaico.

# 6b) Solo mosaico: se quitan los atajos que alternan ventanas flotantes
#     (teclado Super+Shift+Espacio y raton Super+clic central). Asi las ventanas
#     nunca se superponen. Super+F maximiza y restaura (togglefullscreen).
apply_patch "sin flotantes (quita togglefloating de teclado y raton)" '/togglefloating/d'

# 7) Atajos extra: se insertan AL PRINCIPIO de keys[] (dwl usa la primera
#    coincidencia, asi que ganan a los de por defecto). Super+B siempre conserva
#    una funcion: usa el navegador detectado o wmenu como respaldo.
BROWSER_CMD="$(dwl_browser_command)"
if [ -n "$BROWSER_CMD" ]; then
  info "Super+B abrira el navegador: $BROWSER_CMD"
else
  BROWSER_CMD="wmenu-run"
  warn "No se encontro un navegador instalado; Super+B abrira el lanzador wmenu"
fi
KEYS_FILE="$(mktemp 2>/dev/null || echo /tmp/dwl-keys.$$)"
cat > "$KEYS_FILE" <<KEYS
	{ MODKEY,                    XKB_KEY_f,           togglefullscreen, {0} },
KEYS
printf '\t{ MODKEY,                    XKB_KEY_b,           spawn,            SHCMD("%s &") },\n' "$BROWSER_CMD" >> "$KEYS_FILE"
cat >> "$KEYS_FILE" <<KEYS
	{ MODKEY,                    XKB_KEY_r,           spawn,            SHCMD("foot -e lf &") },
	{ MODKEY,                    XKB_KEY_t,           spawn,            {.v = termcmd} },
	{ MODKEY,                    XKB_KEY_w,           spawn,            SHCMD("/usr/local/bin/dwlb-toggle") },
	{ MODKEY|WLR_MODIFIER_SHIFT, XKB_KEY_w,           spawn,            SHCMD("/usr/local/bin/dwlb-flip") },
	{ MODKEY|WLR_MODIFIER_SHIFT, XKB_KEY_e,           quit,             {0} },
KEYS
# Sustituir cualquier Super+B previo por el navegador seleccionado, sin
# eliminar el atajo ni afectar a combinaciones con modificadores distintos.
if grep -q '^static const Key keys\[\] = {' config.h; then
  sed -i '/^[[:space:]]*{[[:space:]]*MODKEY,[[:space:]]*XKB_KEY_b,/d' config.h
  sed -i "/^static const Key keys\[\] = {/r $KEYS_FILE" config.h
  ok "  config.h: atajos extra aplicados (Super+B: $BROWSER_CMD)"
else
  warn "  config.h: no encontre el array keys[] (atajos extra omitidos)"
fi
rm -f "$KEYS_FILE"

# 8) Layouts: solo Super+Space. Se quitan los setlayout de Super+M (monocle) y Super+T (mosaico) de dwl,
#    y el segundo layout de dwl arranca en monocle, asi Super+Space alterna mosaico <-> monocle.
apply_patch "quita Super+M y Super+T setlayout de dwl (solo Super+Space)" '/XKB_KEY_m,.*setlayout/d;/XKB_KEY_t,.*setlayout/d'

# 8) Rueda del raton + Super = volumen (los ejes vienen vacios en dwl)
apply_patch "volumen con Super+rueda" \
  's|^\([[:space:]]*\){ 0, 0, NULL, {0} },|\1{ MODKEY, AxisUp,   spawn, SHCMD("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+") },\n\1{ MODKEY, AxisDown, spawn, SHCMD("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-") },\n\1{ 0, 0, NULL, {0} },|'

# --- FIX 15: el commit fijado ya declara wlroots-0.20 ---
# No reescribimos config.mk para aceptar otra serie: la validacion anterior
# ya descarto wlroots generico y versiones incompatibles.

# --- Parche IPC de dwl (pastilla del tag activo y [] = en la barra) ---
# dwl upstream no tiene IPC: sin el parche dwlb no sabe que tags estan
# activos. Si el parche no aplica o no compila, se sigue sin el (la barra
# arranca con -no-ipc y no marca el tag activo). No detiene la instalacion.
IPC_OK=0
# Herramientas que el parche necesita: si falta una, el parche NO se aplica
# y dwl se compila sin IPC en silencio (pasaba en Fedora sin 'patch').
for c in patch perl awk sed curl; do
  command -v "$c" >/dev/null 2>&1 || warn "Falta '$c': el parche IPC no se podra aplicar (instalalo y vuelve a correr el instalador)"
done
git checkout -q -- Makefile dwl.c config.def.h 2>/dev/null
rm -f protocols/dwl-ipc-unstable-v2.xml dwl.c.rej dwl.c.orig
# 1.0.36: parche IPC fijado a commit y verificado con sha256 (antes: rama main sin checksum)
if curl -fsSL https://codeberg.org/dwl/dwl-patches/raw/commit/fd5e06a50dfba552c0d3b34eba6a2ed656726f5c/patches/ipc/ipc.patch -o /tmp/dwl-ipc.patch 2>/dev/null \
   && echo "9d553e3956cd35960ec31d1375fc256ab7bee605d1912d491716c9830a783ca6  /tmp/dwl-ipc.patch" | sha256sum -c - >/dev/null 2>&1; then
  patch -p1 -N --no-backup-if-mismatch < /tmp/dwl-ipc.patch >/tmp/dwl-ipc.log 2>&1
  # Un bloque (prototipos dwl_ipc_*) no encaja en dwl main: se inserta a mano
  if [ -f dwl.c.rej ]; then
    awk '/^\+static .*dwl_ipc/ { sub(/^\+/, ""); print }' dwl.c.rej > /tmp/dwl-ipc-protos.txt
    if [ -s /tmp/dwl-ipc-protos.txt ] && grep -q '^static Monitor \*dirtomon(enum wlr_direction dir);$' dwl.c; then
      sed -i '/^static Monitor \*dirtomon(enum wlr_direction dir);$/r /tmp/dwl-ipc-protos.txt' dwl.c
      rm -f dwl.c.rej
    fi
  fi
  if [ -f dwl.c ] && grep -q 'dwl_ipc_manager_bind' dwl.c; then
    # El parche original llama a focusclient() con 2 argumentos; dwl main usa 3 (c, layersurface, lift)
    sed -i 's/focusclient(focustop(monitor), 1);/focusclient(focustop(monitor), NULL, 1);/' dwl.c
    # El parche original crea el global IPC dos veces: se deja solo la primera
    awk '/wl_global_create\(dpy, &zdwl_ipc_manager_v2_interface/ { if (seen++) next } { print }' dwl.c > /tmp/dwl-ipc-dwl.c && mv /tmp/dwl-ipc-dwl.c dwl.c
    # El XML del parche trae un evento focused_geometry (indice 10) que dwlb (main) no conoce:
    # dwlb falla con "has no event 10". Se quita del XML y del envio en dwl.c
    sed -i '/<event name="focused_geometry"/,/<\/event>/d' protocols/dwl-ipc-unstable-v2.xml
    perl -0pi -e 's/\tif \(wl_resource_get_version\(ipc_output->resource\) >= ZDWL_IPC_OUTPUT_V2_FULLSCREEN_SINCE_VERSION\) \{\n\t\tzdwl_ipc_output_v2_send_focused_geometry\(.*?\);\n\t\}\n//s' dwl.c
  fi
  if [ ! -f dwl.c.rej ] && grep -q 'dwl_ipc_manager_bind' dwl.c && [ -f protocols/dwl-ipc-unstable-v2.xml ]; then
    IPC_OK=1
  else
    git checkout -q -- Makefile dwl.c config.def.h 2>/dev/null
    rm -f protocols/dwl-ipc-unstable-v2.xml dwl.c.rej dwl.c.orig
    warn "Parche IPC de dwl no aplicado: la barra no marcara el tag activo"
  fi
else
  warn "No pude bajar el parche IPC (sin red?): la barra no marcara el tag activo"
fi

# 9) Super+Space: dwl crea el segundo layout de cada monitor. Upstream actual lo pone en
#    FLOTANTE (layouts[1]); aqui se fija en monocle (layouts[2]). Se cubren las dos formas
#    del codigo (dwl nuevo y antiguo). Si ninguna coincide, el aviso lo dice.
perl -0pi -e 's/m->lt\[1\] = &layouts\[LENGTH\(layouts\) > 1 && r->lt != &layouts\[1\]\];/m->lt[1] = &layouts[2];/; s/m->lt\[0\] = m->lt\[1\] = r->layout;/m->lt[0] = r->layout;\n\tm->lt[1] = \&layouts[2];/' dwl.c
if grep -q 'm->lt\[1\] = &layouts\[2\];' dwl.c; then
  ok "  dwl.c: Super+Space alterna mosaico <-> monocle"
else
  warn "  dwl.c: no encontre donde fijar monocle como segundo layout (Super+Space no alternara)"
fi

make clean 2>/dev/null
if ! make; then
  if [ "$IPC_OK" = 1 ]; then
    warn "dwl con parche IPC no compilo: reintento sin el parche"
    IPC_OK=0
    git checkout -q -- Makefile dwl.c config.def.h 2>/dev/null
    rm -f protocols/dwl-ipc-unstable-v2.xml
    make clean 2>/dev/null
  fi
  make || err "Error compilando dwl. Mira el error de arriba (suele ser wlroots)."
fi
sudo make install
if [ "$FAMILIA" = "fedora" ]; then
  # SDDM lanza 'dwl' por nombre: el binario real pasa a dwl-bin y 'dwl' es un envoltorio
  sudo mv -f /usr/local/bin/dwl /usr/local/bin/dwl-bin
  printf '#!/bin/sh\nexec /usr/local/bin/dwl-session "$@"\n' | sudo tee /usr/local/bin/dwl >/dev/null
  sudo chmod +x /usr/local/bin/dwl
  ok "Fedora: dwl-bin (binario) + dwl (envoltorio para SDDM)"
fi
if [ "$IPC_OK" = 1 ]; then
  sudo mkdir -p /usr/local/share/dwl && sudo touch /usr/local/share/dwl/ipc
  ok "dwl compilado e instalado (con parche IPC: pastilla del tag activo)"
else
  sudo rm -f /usr/local/share/dwl/ipc
  ok "dwl compilado e instalado (sin parche IPC)"
fi

hdr "COMPILAR DWLB"
# ---------- Compilar dwlb ----------
echo
info "Compilando dwlb (barra de estado)..."
cd "$REAL_HOME" || exit 1
if [ ! -d dwlb ]; then
  if ! clone_source_to_home dwlb https://github.com/kolunmi/dwlb.git "$REAL_HOME/dwlb"; then
    err "No se pudo descargar dwlb en $REAL_HOME/dwlb. Revisa los permisos del home y la conexión; no se compiló dwlb."
  fi
fi
cd "$REAL_HOME/dwlb" || err "No se pudo entrar en $REAL_HOME/dwlb"
# Fijar dwlb al commit conocido (y compatible con el parche de compatibilidad de arriba)
checkout_source_commit "$DWLB_COMMIT" dwlb || err "No se pudo fijar dwlb en $DWLB_COMMIT. No se compilara otra version."
ok "dwlb fijado en $DWLB_COMMIT"
[ "$(stat -c %U . 2>/dev/null)" != "$REAL_USER" ] && sudo chown -R "$REAL_USER:$REAL_USER" .
[ -f config.def.h ] && [ ! -f config.h ] && cp config.def.h config.h
# Parche compatibilidad versiones nuevas de wayland
if grep -qE 'zwlr_layer_shell_v1_interface, [0-9]+\)' dwlb.c 2>/dev/null; then
  V=$(grep -oE 'zwlr_layer_shell_v1_interface, [0-9]+\)' dwlb.c | head -n1 | sed -n 's/.*, *\([0-9]*\))/\1/p')
  [ -n "$V" ] && [ "$V" -gt 1 ] && sed -i "s|&zwlr_layer_shell_v1_interface, $V)|\&zwlr_layer_shell_v1_interface, (version < $V ? version : $V))|" dwlb.c
fi
make clean 2>/dev/null
make
sudo make install
ok "dwlb instalado (el aviso fcft_set_scaling_filter es normal)"

hdr "TEMA DE LA BARRA Y TERMINAL"
# ---------- Tema dwlb ----------
# dwlb NO lee un archivo de config por si mismo: sus opciones van por linea
# de comandos. /usr/local/bin/dwl-status-runner lee este archivo (una opcion
# por linea, '#' = comentario) y se las pasa a dwlb al arrancar.
DWL_FONT_FAMILY="$(dwl_font_family)"
info "Fuente para dwlb y foot: $DWL_FONT_FAMILY"
sudo -u "$REAL_USER" mkdir -p "$REAL_HOME/.config/dwlb"
cat > "$REAL_HOME/.config/dwlb/config" <<EOF
# Tema de la barra (dwlb). Colores RRGGBB o RRGGBBAA (AA = opacidad, bf = 75%).
-font "$DWL_FONT_FAMILY:size=$DWLB_FONT_SIZE"
-vertical-padding 6
-no-bottom
-tags 9 1 2 3 4 5 6 7 8 9
-active-fg-color 1a1b26
-active-bg-color 7dcfff
-occupied-fg-color c0caf5
-occupied-bg-color 3b4261bf
-inactive-fg-color 7f849c
-inactive-bg-color 1a1b26bf
-urgent-fg-color 1a1b26
-urgent-bg-color f7768e
-middle-bg-color 1a1b26bf
-middle-bg-color-selected 1a1b26bf
-status-commands
EOF
sudo chown -R "$REAL_USER:$REAL_USER" "$REAL_HOME/.config" 2>/dev/null
ok "Tema dwlb escrito en $REAL_HOME/.config/dwlb/config"

# ---------- Terminal foot transparente (como el st de la captura) ----------
sudo -u "$REAL_USER" mkdir -p "$REAL_HOME/.config/foot"
FOOT_INI="$REAL_HOME/.config/foot/foot.ini"
# foot cambio el nombre de la seccion de colores: [colors] (foot antiguo, p. ej. 1.21 de Debian 13)
# -> [colors-dark] (foot nuevo: Fedora 44 avisa, Arch la rechaza como error). En vez de adivinar
# por distro, se pregunta a foot instalado cual acepta. Asi cada distro usa la que entiende.
foot_colors_sec(){
  _t="$(mktemp 2>/dev/null || echo /tmp/foot-probe.$$)"
  printf '[colors-dark]\nbackground=000000\n' > "$_t"
  _out="$(foot --check-config -c "$_t" 2>&1)"; _rc=$?
  rm -f "$_t"
  if [ "$_rc" -eq 0 ] && ! printf '%s' "$_out" | grep -qi 'invalid'; then
    echo "[colors-dark]"
  else
    echo "[colors]"
  fi
}
FOOT_COLORS_SEC="$(foot_colors_sec)"
[ -f "$FOOT_INI" ] && [ ! -f "$FOOT_INI.bak" ] && cp "$FOOT_INI" "$FOOT_INI.bak"
cat > "$FOOT_INI" <<EOF
[main]
font=$DWL_FONT_FAMILY:size=$DWLB_FONT_SIZE

$FOOT_COLORS_SEC
background=1a1b26
foreground=c0caf5
regular0=15161e
regular1=f7768e
regular2=9ece6a
regular3=e0af68
regular4=7aa2f7
regular5=bb9af7
regular6=7dcfff
regular7=a9b1d6
bright0=414868
bright1=f7768e
bright2=9ece6a
bright3=e0af68
bright4=7aa2f7
bright5=bb9af7
bright6=7dcfff
bright7=c0caf5
# Transparencia del fondo: 0 = invisible, 1 = opaco
alpha=0.75
EOF
sudo chown -R "$REAL_USER:$REAL_USER" "$REAL_HOME/.config" 2>/dev/null
ok "Terminal foot con fondo transparente (alpha 0.75): $FOOT_INI"

# ---------- Estado de la barra ----------
# Bloques entre corchetes, como en la barra de dwm. ^fg(HEX) = color (sintaxis dwlb).
sudo tee /usr/local/bin/dwlb-status >/dev/null <<'STAT'
#!/bin/sh
# Imprime UNA linea de estado y termina. La llama cada 5 s el runner.
C=7dcfff   # cian: corchetes
G=9ece6a   # verde: etiquetas
W=c0caf5   # blanco: valores
blk(){ printf '^fg(%s)[^fg(%s)%s ^fg(%s)%s^fg(%s)] ' "$C" "$G" "$1" "$W" "$2" "$C"; }
V=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null | awk '{printf "%d", $2*100}')
BAT=""
for B in /sys/class/power_supply/BAT*; do
  [ -r "$B/capacity" ] || continue
  CAP=$(cat "$B/capacity" 2>/dev/null)
  ST=$(cat "$B/status" 2>/dev/null | cut -c1)
  [ -n "$CAP" ] && BAT="$CAP%$ST" && break
done
CPU=$(cut -d' ' -f1 /proc/loadavg)
RAM=$(awk '/^MemTotal:/{t=$2} /^MemAvailable:/{a=$2} END{printf "%.1fG",(t-a)/1048576}' /proc/meminfo)
D=$(date '+%H:%M %d/%m')
blk CPU "$CPU"
blk RAM "$RAM"
[ -n "$BAT" ] && blk BAT "$BAT"
blk VOL "${V:-0}%"
printf '^fg(%s)%s\n' "$W" "$D"
STAT
sudo chmod +x /usr/local/bin/dwlb-status

hdr "BARRA Y FONDO"
# ---------- Runner barra + wallpaper ----------
sudo tee /usr/local/bin/dwl-status-runner >/dev/null <<'RUN'
#!/bin/sh
# Fondo (swaybg) + barra (dwlb) + estado.
# La barra lee ~/.config/dwlb/config (una opcion por linea; '#' = comentario).
# Con el parche IPC de dwl (/usr/local/share/dwl/ipc) usa -ipc, que marca el
# tag activo; si no, -no-ipc.
# dwl escribe el estado en el stdin de este script. Sin IPC lo consume dwlb;
# con IPC lo drena un proceso aparte porque dwlb no lee stdin.
# Vigilante: si la barra se cierra la sesion NO se cae: el bucle la relanza.
SB=""; PB=""; DP=""
HIDDEN="$HOME/.cache/dwlb-hidden"
CONF="$HOME/.config/dwlb/config"
clean(){
  [ -n "$PB" ] && kill "$PB" 2>/dev/null
  [ -n "$DP" ] && kill "$DP" 2>/dev/null
  [ -n "$SB" ] && kill "$SB" 2>/dev/null
  wait 2>/dev/null
}
trap clean EXIT
mkdir -p "$HOME/Pictures" "$HOME/.cache"

# dwl conecta este stdin a un pipe. Guardalo ANTES de lanzar comandos en
# segundo plano: en un shell no interactivo estos reciben /dev/null si no hay
# una redirection explicita. fd 0 queda cerrado en el runner para que nadie
# mas consuma el estado por accidente.
exec 3<&0 || exit 1
IPC=0
if [ -f /usr/local/share/dwl/ipc ]; then
  IPC=1
  # dwlb -ipc no lee stdin: recibe /dev/null y el pipe se drena aparte.
  # Asi dwl no se bloquea y dwlb no depende de un EOF del pipe de estado.
  cat <&3 3<&- >/dev/null 2>&1 &
  DP=$!
  exec <&-
  exec 3<&-
else
  # Sin IPC, dwlb si lee el pipe. El runner conserva fd 3 para relanzarlo;
  # dwlb recibe una copia en fd 0 y no hereda el descriptor adicional.
  exec <&-
fi

if [ -f "$HOME/Pictures/wallpaper.jpg" ] && command -v swaybg >/dev/null; then
  swaybg -i "$HOME/Pictures/wallpaper.jpg" -m fill < /dev/null >/dev/null 2>&1 & SB=$!
fi
# Opciones de dwlb: cada linea del archivo son argumentos
set --
if [ -f "$CONF" ]; then
  while IFS= read -r L || [ -n "$L" ]; do
    case $L in ''|\#*) continue ;; esac
    eval "set -- \"\$@\" $L"
  done < "$CONF"
fi
# El modo elegido aqui debe ser el ultimo: una opcion IPC del archivo no puede
# cambiar el contrato sobre quien lee el pipe.
if [ "$IPC" -eq 1 ]; then
  set -- "$@" -ipc
else
  set -- "$@" -no-ipc
fi
if [ -f "$HIDDEN" ]; then
  set -- "$@" -hidden
fi
while :; do
  if [ -z "$PB" ] || ! kill -0 "$PB" 2>/dev/null; then
    if [ "$IPC" -eq 1 ]; then
      dwlb "$@" </dev/null &
    else
      # <&3 conserva el pipe de dwl; 3<&- evita heredar otro descriptor.
      dwlb "$@" <&3 3<&- &
    fi
    PB=$!
    sleep 1
  fi
  if [ -n "$PB" ]; then
    # Ocultar por socket sin matar dwlb: debe seguir leyendo el estado.
    # Al mostrar, dwlb-toggle envia show; no hace falta reabrirla aqui.
    if [ -f "$HIDDEN" ]; then
      dwlb -hide all >/dev/null 2>&1
    fi
    # Una linea de estado personalizada cada 5 s.
    dwlb -status all "$(dwlb-status)" 2>/dev/null
  fi
  sleep 5
done
RUN
sudo chmod +x /usr/local/bin/dwl-status-runner

# ---------- Super+W: ocultar/mostrar barra · Super+Shift+W: arriba/abajo ----------
sudo tee /usr/local/bin/dwlb-toggle >/dev/null <<'TOG'; sudo chmod +x /usr/local/bin/dwlb-toggle
#!/bin/sh
# Oculta o muestra la barra sin matar dwlb: debe seguir leyendo el estado de dwl.
F="$HOME/.cache/dwlb-hidden"
mkdir -p "$HOME/.cache"
if [ -f "$F" ]; then
  rm -f "$F"
  dwlb -show all >/dev/null 2>&1
else
  : > "$F"
  dwlb -hide all >/dev/null 2>&1
fi
exit 0
TOG
sudo tee /usr/local/bin/dwlb-flip >/dev/null <<'FLIP'; sudo chmod +x /usr/local/bin/dwlb-flip
#!/bin/sh
# Mueve la barra por socket, sin detener al lector del estado de dwl.
# Conserve '-no-bottom' para que el proximo inicio respete la posicion elegida.
C="$HOME/.config/dwlb/config"
mkdir -p "$HOME/.config/dwlb"; [ -f "$C" ] || : > "$C"
if grep -q '^[[:space:]]*-no-bottom' "$C"; then
  sed -i 's|^[[:space:]]*-no-bottom|#-no-bottom|' "$C"
  dwlb -set-top all >/dev/null 2>&1
elif grep -q '^#-no-bottom' "$C"; then
  sed -i 's|^#-no-bottom|-no-bottom|' "$C"
  dwlb -set-bottom all >/dev/null 2>&1
else
  echo '-no-bottom' >> "$C"
  dwlb -set-bottom all >/dev/null 2>&1
fi
exit 0
FLIP
ok "Scripts de barra: dwlb-toggle (Super+W) y dwlb-flip (Super+Shift+W)"

# ---------- Wallpaper por defecto ----------
sudo -u "$REAL_USER" mkdir -p "$REAL_HOME/Pictures"
# Se descarga si no hay fondo, o si el que hay lo puso este instalador antes
# (marca .wallpaper-instalador). Un fondo que tu copiaste a mano no se toca.
# Fuentes en orden: wallpaperaccess.com da 403 a algunas redes (p. ej. VirtualBox);
# si falla, se usa Wikimedia Commons (CC BY-SA 4.0). Se valida que sea JPEG o PNG.
WALL="$REAL_HOME/Pictures/wallpaper.jpg"
WALL_MARK="$REAL_HOME/Pictures/.wallpaper-instalador"
wallpaper_bajar(){
  rm -f "$WALL.tmp"
  curl -fsSL --max-time 60 -A "$2" -e "$3" -o "$WALL.tmp" "$1" 2>/dev/null || return 1
  [ -s "$WALL.tmp" ] || return 1
  case "$(head -c 4 "$WALL.tmp" | od -An -tx1 | tr -d ' \n')" in
    ffd8ff*|89504e47) return 0 ;;
  esac
  return 1
}
if [ ! -f "$WALL" ] || [ -f "$WALL_MARK" ]; then
  info "Descargando wallpaper por defecto..."
  _origen=""
  if wallpaper_bajar "https://wallpaperaccess.com/download/anime-4k-laptop-8523463" \
      "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36" \
      "https://wallpaperaccess.com/"; then
    _origen="wallpaperaccess.com/download/anime-4k-laptop-8523463"
  elif wallpaper_bajar "https://upload.wikimedia.org/wikipedia/commons/thumb/2/2b/120408_Pheriche_Pano_4k.jpg/1920px-120408_Pheriche_Pano_4k.jpg" \
      "install-dwl/1.0 (wallpaper por defecto)" "https://commons.wikimedia.org/"; then
    _origen="Wikimedia Commons: 120408 Pheriche Pano 4k.jpg, CC BY-SA 4.0 (https://commons.wikimedia.org/wiki/File:120408_Pheriche_Pano_4k.jpg)"
  fi
  if [ -n "$_origen" ]; then
    mv -f "$WALL.tmp" "$WALL"
    printf '%s\n' "$_origen" | sudo -u "$REAL_USER" tee "$WALL_MARK" >/dev/null
    ok "Wallpaper descargado de: $_origen"
  else
    rm -f "$WALL.tmp"
    warn "No se pudo bajar el wallpaper (sin red o bloqueado). Copia una imagen a ~/Pictures/wallpaper.jpg"
  fi
  sudo chown "$REAL_USER:$REAL_USER" "$WALL" "$WALL_MARK" 2>/dev/null
fi

hdr "CHULETA DE ATAJOS"
# ---------- Chuleta de atajos ----------
cat > "$REAL_HOME/Atajos.txt" <<'ATAJ'
================================================
 ATAJOS DE DWL   (instalado por install-dwl)
================================================
 Super = la tecla Windows (⌘ en teclados Mac)

 VENTANAS
   Super + D                Lanzador de aplicaciones (wmenu)
   Super + Enter            Terminal (foot)
   Super + T                Terminal (foot)
   Super + B                __BROWSER__
   Super + R                Gestor de archivos (lf)
   Super + Q                Cerrar la ventana
   Super + J / Super + K    Siguiente / anterior ventana
   Super + H / Super + L    Achicar / agrandar el area maestra

 TAGS (escritorios)
   Super + 1..9             Ir a ese tag
   Super + Shift + 1..9     Mover la ventana a ese tag
   Super + Ctrl + 1..9      Mostrar / ocultar ese tag
   Super + Tab              Volver al tag anterior
   Super + 0                Ver todos los tags a la vez
   Super + , / Super + .    Monitor anterior / siguiente

 LAYOUTS
   Super + F                Maximizar / restaurar la ventana (alterna con mosaico)
   Super + Espacio          Alterna mosaico <-> monocle (unico atajo de layout)

 BARRA
   Super + W                Ocultar / mostrar la barra
   Super + Shift + W        Mover la barra arriba / abajo
   Super + rueda del raton  Subir / bajar el volumen

 SESION
   Super + Shift + E        Cerrar la sesion
   Super + Shift + Q        Cerrar la sesion
   Ctrl + Alt + Backspace   Cerrar la sesion
   Ctrl + Alt + F1..F12     Cambiar de consola (tu salida de emergencia)

 RATON
   Super + clic izquierdo   Mover la ventana
   Super + clic derecho     Redimensionar

------------------------------------------------
 ARCHIVOS Y COMANDOS
   ~/dwl/config.h                 Atajos y colores -> luego: dwl-rebuild
   ~/.config/dwlb/config          Fuente, colores y tags de la barra
   ~/.config/foot/foot.ini        Terminal con fondo transparente
   /usr/local/bin/dwlb-status     Bloques de estado (CPU, RAM, BAT, VOL)
   /usr/local/bin/dwl-session     Lo que arranca con la sesion
   ~/Pictures/wallpaper.jpg       Tu fondo de pantalla
   nano ~/Atajos.txt              Esta chuleta
------------------------------------------------
ATAJ
# Mantener Super+B en la chuleta y mostrar el comando realmente elegido.
sed -i "s|__BROWSER__|$BROWSER_CMD|" "$REAL_HOME/Atajos.txt"
sudo chown "$REAL_USER:$REAL_USER" "$REAL_HOME/Atajos.txt" 2>/dev/null
ok "Chuleta de atajos en ~/Atajos.txt"

hdr "SESION DWL"
# ---------- Script de sesion dwl ----------
info "Creando script de sesion..."
grep -qw hypervisor /proc/cpuinfo && VM_FLAGS="export WLR_NO_HARDWARE_CURSORS=1 WLR_RENDERER=pixman" || VM_FLAGS=""
# Fedora: SDDM lanza el binario 'dwl' (envoltorio), y el real es dwl-bin. El runner
# escribe su salida en ~/.cache/dwl-runner.log. Las demas distros no cambian.
# 1.0.39: en Fedora, ~/.cache debe existir ANTES de abrir el log (el mkdir del runner llega tarde)
DWL_PRE=""
if [ "$FAMILIA" = "fedora" ]; then
  DWL_PRE='mkdir -p "$HOME/.cache"'
  DWL_EXEC='dwl-bin -s "/usr/local/bin/dwl-status-runner >$HOME/.cache/dwl-runner.log 2>&1"'
else
  DWL_EXEC="dwl -s /usr/local/bin/dwl-status-runner"
fi
sudo tee /usr/local/bin/dwl-session >/dev/null <<EOF
#!/bin/sh
export XDG_SESSION_TYPE=wayland XDG_CURRENT_DESKTOP=dwl MOZ_ENABLE_WAYLAND=1 QT_QPA_PLATFORM=wayland GDK_BACKEND=wayland,x11 XKB_DEFAULT_LAYOUT=$KB_LAYOUT
$VM_FLAGS
if [ ! -d "\$XDG_RUNTIME_DIR" ] || [ "\$(stat -c %u "\$XDG_RUNTIME_DIR" 2>/dev/null)" != "\$(id -u)" ]; then
  export XDG_RUNTIME_DIR="\$HOME/.xdg-runtime"
  mkdir -p "\$XDG_RUNTIME_DIR"; chmod 700 "\$XDG_RUNTIME_DIR"
fi
P=""
start_daemon(){
  name="\$1"; shift
  pgrep -u "\$(id -u)" -x "\$name" >/dev/null && return 0
  command -v "\$name" >/dev/null && { "\$@" >/dev/null 2>&1 & P="\$P \$!"; }
}
clean(){ for p in \$P; do kill "\$p" 2>/dev/null; done; wait 2>/dev/null; }
trap clean EXIT
start_daemon pipewire pipewire
start_daemon wireplumber wireplumber
command -v pipewire-pulse >/dev/null && start_daemon pipewire-pulse pipewire-pulse
$DWL_PRE
$DWL_EXEC
clean
EOF
sudo chmod +x /usr/local/bin/dwl-session
ok "dwl-session creado en /usr/local/bin/dwl-session"

# ---------- Utilidades de recompilacion ----------
sudo tee /usr/local/bin/dwl-rebuild >/dev/null <<'RB'; sudo chmod +x /usr/local/bin/dwl-rebuild
#!/bin/sh
set -e; cd "$HOME/dwl"; make clean; make; sudo make install; echo "dwl recompilado, reinicia sesion."
RB
sudo tee /usr/local/bin/dwlb-rebuild >/dev/null <<'RB'; sudo chmod +x /usr/local/bin/dwlb-rebuild
#!/bin/sh
set -e; cd "$HOME/dwlb"; git pull --ff-only; make clean; make; sudo make install; echo "dwlb recompilado, reinicia sesion."
RB
# Fedora: dwl-rebuild no debe pisar el envoltorio; instala solo el binario en dwl-bin
if [ "$FAMILIA" = "fedora" ]; then
sudo tee /usr/local/bin/dwl-rebuild >/dev/null <<'RB'; sudo chmod +x /usr/local/bin/dwl-rebuild
#!/bin/sh
set -e; cd "$HOME/dwl"; make clean; make; sudo install -m755 dwl /usr/local/bin/dwl-bin; echo "dwl recompilado, reinicia sesion."
RB
fi

# ---------- Entrada de sesion Wayland ----------
sudo mkdir -p /usr/share/wayland-sessions
sudo tee /usr/share/wayland-sessions/dwl.desktop >/dev/null <<DSK
[Desktop Entry]
Name=dwl
Exec=/usr/local/bin/dwl-session
Type=Application
DesktopNames=dwl
DSK
ok "Sesion Wayland registrada: /usr/share/wayland-sessions/dwl.desktop"


# =========================================================================
# =========================================================================
#   BLOQUE FINAL — INICIO DE SESION (greetd + tuigreet)
#   Debe quedar SIEMPRE al final del script: se ejecuta cuando dwl,
#   dwlb, dwl-session y dwl.desktop ya existen. Si se movia antes,
#   tuigreet arrancaba contra una sesion inexistente y greetd caia.
# =========================================================================
# =========================================================================
hdr "INICIO DE SESION"
printf "  %sgreetd / tuigreet · bloque final v%s%s\n" "$DIM" "$VERSION" "$R"

# --- 0) Comprobaciones previas: la sesion tiene que existir YA ---
for f in /usr/local/bin/dwl-session /usr/local/bin/dwl-status-runner /usr/share/wayland-sessions/dwl.desktop; do
  if [ ! -f "$f" ]; then
    err "Falta $f — el bloque de inicio de sesion no puede continuar."
  fi
done
[ -x /usr/local/bin/dwl-session ] || sudo chmod +x /usr/local/bin/dwl-session
ok "Sesion dwl verificada antes de tocar greetd"

# --- 0b) FIX 11: la sesion ya se detecto antes de configurar servicios ---
# En tty1 tu shell ES el servicio agetty-tty1; pararlo = suicidio.
if [ "$IN_SESSION" -eq 1 ]; then
  info "Sesion detectada en ${CUR_TTY:-tty?}: greetd se activara en el REINICIO (modo seguro)."
else
  info "Sin sesion en tty1 (${CUR_TTY:-sin tty}): greetd se puede arrancar ahora mismo."
fi

# Resolver y validar los binarios ANTES de desactivar otro gestor. Si APT no
# pudo instalar greetd/tuigreet, no debemos dejar al usuario sin un login.
GREETD_BIN=""
TUIGREET_BIN=""
AGREETY_BIN=""
if [ "$USE_GREETD" = 1 ]; then
  for b in /usr/bin/greetd /usr/local/bin/greetd /usr/sbin/greetd; do
    [ -x "$b" ] && GREETD_BIN="$b" && break
  done
  [ -z "$GREETD_BIN" ] && GREETD_BIN="$(command -v greetd 2>/dev/null)"
  for b in /usr/bin/tuigreet /usr/local/bin/tuigreet; do
    [ -x "$b" ] && TUIGREET_BIN="$b" && break
  done
  [ -z "$TUIGREET_BIN" ] && TUIGREET_BIN="$(command -v tuigreet 2>/dev/null)"
  for b in /usr/bin/agreety /usr/sbin/agreety; do
    [ -x "$b" ] && AGREETY_BIN="$b" && break
  done
  [ -z "$AGREETY_BIN" ] && AGREETY_BIN="$(command -v agreety 2>/dev/null)"
  if [ -z "$GREETD_BIN" ] || { [ -z "$TUIGREET_BIN" ] && [ -z "$AGREETY_BIN" ]; }; then
    if [ -n "$DM_FOUND" ]; then
      USE_GREETD=0
      warn "Faltan greetd o un greeter; se conserva el gestor actual: $DM_FOUND"
    else
      err "Faltan greetd o un greeter (tuigreet/agreety); no se desactivara ningun gestor de sesion"
    fi
  fi
fi

if [ "$USE_GREETD" = 1 ]; then
# --- 0c) Quitar otros gestores de sesion (lightdm, gdm, sddm...) ---
# Si hay sesion en marcha NO se paran: matarian la sesion. En ese caso
# lo hace el helper dwl-enable-greetd en el apagado/arranque.
for DM in lightdm gdm gdm3 sddm xdm lxdm ly; do
  if dm_installed "$DM"; then
    if [ "$FAMILIA" = "devuan" ]; then
      if [ "$INIT_SYS" = "runit" ]; then
        if [ "${IN_SESSION:-0}" -eq 1 ]; then
          # No tocar el runsvdir activo: el helper de boot hara el cambio.
          devuan_defer_disable "$DM"
        else
          devuan_runit_disable "$DM"
        fi
        # Fuera de sesion se desactiva ya; en sesion lo hace el helper
        # diferido despues de registrar sus overrides.
        if [ "${IN_SESSION:-0}" -ne 1 ]; then
          devuan_disable_sysv_boot "$DM"
        fi
      else
        # update-rc.d disable y rc-update del solo cambian los enlaces.
        devuan_service_control "$DM" disable >/dev/null 2>&1 || true
        if [ "${IN_SESSION:-0}" -ne 1 ]; then
          devuan_service_control "$DM" stop >/dev/null 2>&1 || true
        fi
      fi
      if [ "${IN_SESSION:-0}" -eq 1 ]; then
        warn "Hay $DM instalado: se desactivara al reiniciar (no ahora, para no cortar tu sesion)"
      else
        info "Desactivando $DM (en su lugar se usa greetd)..."
      fi
      ok "$DM desactivado (no desinstalado)"
    elif [ "${IN_SESSION:-0}" -eq 1 ]; then
      warn "Hay $DM instalado: se desactivara al reiniciar (no ahora, para no cortar tu sesion)"
    else
      info "Desactivando $DM (en su lugar se usa greetd)..."
      if [ "$FAMILIA" = "artix" ] || [ "$FAMILIA" = "alpine" ] || [ "$FAMILIA" = "slackware" ]; then
        native_init_disable_boot "$DM" || true
        native_init_disable_now "$DM" || true
      elif [ "$FAMILIA" = "void" ]; then
        sudo sv down "$DM" >/dev/null 2>&1; sudo rm -f "/var/service/$DM"
      elif [ "$INIT_SYS" = "openrc" ]; then
        sudo rc-update del "$DM" default >/dev/null 2>&1 || true
        sudo rc-service "$DM" stop >/dev/null 2>&1 || true
      else
        sudo systemctl disable --now "$DM.service" >/dev/null 2>&1
      fi
      ok "$DM desactivado (no desinstalado)"
    fi
  fi
done

# --- 1) Binarios ya validados antes de desactivar gestores ---
info "Binario greetd: $GREETD_BIN"
if [ -n "$TUIGREET_BIN" ]; then
  GREETER_KIND=tuigreet
  ok "Greeter: $TUIGREET_BIN"
else
  GREETER_KIND=agreety
  ok "Greeter de respaldo: $AGREETY_BIN"
  warn "tuigreet no esta instalado; agreety solo admite --cmd, sin las opciones graficas de tuigreet"
fi

# --- 2) Usuario del greeter ---
info "Configurando usuario greeter '$GREETER_USER'..."
id -u "$GREETER_USER" >/dev/null 2>&1 || sudo useradd -r -s /sbin/nologin -d /var/lib/greetd "$GREETER_USER"
add_groups "$GREETER_USER" tty video input
sudo mkdir -p /var/lib/greetd /etc/greetd
sudo chown "$GREETER_USER:$GREETER_USER" /var/lib/greetd 2>/dev/null
sudo chmod 700 /var/lib/greetd

# --- 3) FIX 5: botones de power solo si hay loginctl usable ---
# En OpenRC, un binario loginctl de systemd instalado pero inactivo no sirve:
# se exige elogind instalado para habilitar esos botones.
if [ "$GREETER_KIND" = "agreety" ]; then
  POWER_FLAGS=""
  warn "agreety no admite los botones de energia de tuigreet"
elif [ "$FAMILIA" = "devuan" ] || [ "$FAMILIA" = "artix" ] || [ "$FAMILIA" = "alpine" ] || [ "$FAMILIA" = "slackware" ]; then
  POWER_FLAGS=""
  if command -v loginctl >/dev/null 2>&1; then
    _dvl_ok=1
    if [ -n "$TIMEOUT_BIN" ]; then
      "$TIMEOUT_BIN" 5 loginctl list-sessions >/dev/null 2>&1 || _dvl_ok=0
    else
      loginctl list-sessions >/dev/null 2>&1 || _dvl_ok=0
    fi
    if [ "$_dvl_ok" -eq 1 ]; then
      POWER_FLAGS="--power-shutdown 'loginctl poweroff' --power-reboot 'loginctl reboot'"
      ok "loginctl responde: tuigreet con botones de apagar/reiniciar"
    else
      warn "loginctl no responde: tuigreet va sin botones de power"
    fi
  else
    warn "Sin loginctl: tuigreet va sin botones de power"
  fi
elif [ "$INIT_SYS" = "openrc" ] && ! portageq has_version / sys-auth/elogind >/dev/null 2>&1; then
  POWER_FLAGS=""
  warn "OpenRC sin elogind: tuigreet va sin botones de power"
elif command -v loginctl >/dev/null 2>&1; then
  POWER_FLAGS="--power-shutdown 'loginctl poweroff' --power-reboot 'loginctl reboot'"
  ok "loginctl presente: tuigreet con botones de apagar/reiniciar"
else
  POWER_FLAGS=""
  warn "Sin loginctl: tuigreet va sin botones de power"
fi

# agreety no comprende --time, --remember, --asterisks ni los botones de
# energia de tuigreet. Solo se les pasa --cmd cuando ese es el greeter real.
if [ "$GREETER_KIND" = "tuigreet" ]; then
  GREETER_COMMAND="$TUIGREET_BIN --cmd /usr/local/bin/dwl-session --time --remember --asterisks $POWER_FLAGS"
else
  GREETER_COMMAND="$AGREETY_BIN --cmd /usr/local/bin/dwl-session"
fi

# --- 4) /etc/greetd/config.toml ---
# Gentoo OpenRC suele tener agetty en /etc/inittab: tty7 evita el choque.
GREETD_VT=$(gentoo_greetd_vt)
sudo tee /etc/greetd/config.toml >/dev/null <<TOML
[terminal]
vt = $GREETD_VT

[default_session]
command = "$GREETER_COMMAND"
user = "$GREETER_USER"
TOML
sudo chmod 644 /etc/greetd/config.toml
ok "/etc/greetd/config.toml escrito"
printf "%s-------------------------------------------%s\n" "$GREY" "$R"
sudo cat /etc/greetd/config.toml
printf "%s-------------------------------------------%s\n" "$GREY" "$R"

if [ "$FAMILIA" = "void" ]; then

  # --- 5a) FIX 10: pam_turnstile solo si el modulo existe ---
  if [ -f /etc/pam.d/greetd ] && ! grep -q pam_turnstile.so /etc/pam.d/greetd; then
    if ls /usr/lib/security/pam_turnstile.so /usr/lib64/security/pam_turnstile.so >/dev/null 2>&1 \
       && [ -L /var/service/turnstiled ]; then
      printf '\nsession optional pam_turnstile.so\n' | sudo tee -a /etc/pam.d/greetd >/dev/null
      ok "pam_turnstile anadido a /etc/pam.d/greetd"
    else
      warn "pam_turnstile omitido (modulo o turnstiled ausente) para no romper el login"
    fi
  fi

  # --- 6a) FIX 6: servicio runit con ruta ABSOLUTA y sin 'down' ---
  sudo mkdir -p /etc/sv/greetd
  sudo rm -f /etc/sv/greetd/down /var/service/greetd/down
  sudo tee /etc/sv/greetd/run >/dev/null <<RUN
#!/bin/sh
# greetd DEBE correr como ROOT: gestiona VTs, PAM y abre las sesiones.
# v1.0 lo lanzaba con 'chpst -u greetd:greetd' -> moria al instante.
# Se usa ruta ABSOLUTA porque runit NO hereda el PATH de tu usuario:
# con 'exec greetd' a secas el servicio se quedaba down para siempre.
sleep 2
# Autocuracion de tty1: si aun queda un agetty viejo viviendo en tty1,
# se retira su enlace y su proceso (idempotente; no toca tty2..tty6).
rm -f /var/service/agetty-tty1
pkill -f '/usr/bin/agetty.*tty1' 2>/dev/null
sleep 1
exec $GREETD_BIN -c /etc/greetd/config.toml 2>&1
RUN
  sudo chmod 755 /etc/sv/greetd/run

  # --- 7a) FIX 7: servicio de log para poder diagnosticar ---
  if command -v svlogd >/dev/null 2>&1; then
    sudo mkdir -p /etc/sv/greetd/log /var/log/greetd
    sudo tee /etc/sv/greetd/log/run >/dev/null <<'LOG'
#!/bin/sh
mkdir -p /var/log/greetd
exec svlogd -tt /var/log/greetd
LOG
    sudo chmod 755 /etc/sv/greetd/log/run
    ok "Log de greetd en /var/log/greetd/current"
  else
    warn "svlogd no disponible: sin log de greetd (instala 'runit'/'socklog' para tenerlo)"
  fi

  # --- 8a0) Helper idempotente: activar greetd en tty1 ---
  sudo tee /usr/local/sbin/dwl-enable-greetd >/dev/null <<'EN'
#!/bin/sh
# Activa greetd en tty1 y retira agetty-tty1 y otros gestores de sesion.
# Idempotente y silencioso: se ejecuta en el apagado (rc.shutdown),
# en el arranque (rc.local) o a mano.
rm -f /var/service/agetty-tty1
pkill -f '/usr/bin/agetty.*tty1' 2>/dev/null
for dm in lightdm gdm sddm xdm lxdm; do
  rm -f "/var/service/$dm"
  command -v systemctl >/dev/null 2>&1 && systemctl disable "$dm.service" 2>/dev/null
done
sleep 0.5
ln -sfn /etc/sv/greetd /var/service/
exit 0
EN
  sudo chmod 755 /usr/local/sbin/dwl-enable-greetd

  # --- 8a) FIX 11: si hay sesion en marcha, NO se toca /var/service ---
  if [ "$IN_SESSION" -eq 1 ]; then
    # ===== MODO DIFERIDO: no se toca NADA de /var/service =====
    warn "Estas dentro de una sesion (${CUR_TTY:-tty?}): no se toca agetty ni /var/service"
    info "   Motivo: parar agetty-tty1 mataria tu propia sesion y dejaria tty1 muerto."
    info "   Se programa el cambio para que se aplique solo, sin riesgo."
    # Dos ganchos, ambos idempotentes:
    #   /etc/rc.shutdown -> se aplica al apagar/reiniciar
    #   /etc/rc.local    -> red de seguridad si apagas con el boton
    for RC in /etc/rc.shutdown /etc/rc.local; do
      [ -f "$RC" ] || printf '#!/bin/sh\n# Creado por install-dwl\n' | sudo tee "$RC" >/dev/null
      if ! sudo grep -q 'dwl-enable-greetd' "$RC" 2>/dev/null; then
        printf '\n# install-dwl: greetd en tty1 a partir del proximo arranque\n[ -x /usr/local/sbin/dwl-enable-greetd ] && /usr/local/sbin/dwl-enable-greetd\n' | sudo tee -a "$RC" >/dev/null
      fi
      sudo chmod +x "$RC"
    done
    ok "Activacion programada en /etc/rc.shutdown y /etc/rc.local"
    ok "Servicio greetd creado en /etc/sv/greetd y config en /etc/greetd/config.toml"
    DEFERRED=1
  fi

  if [ "$DEFERRED" -eq 0 ]; then
  # ===== MODO ACTIVO (tty2+, ssh, ...): se puede tocar tty1 sin riesgo =====
  info "Paso 1/4: retirando agetty de tty1..."
  srun sv force-stop agetty-tty1 || true
  srun rm -f /var/service/agetty-tty1 || true
  info "Paso 2/4: habilitando greetd en /var/service..."
  srun ln -sfn /etc/sv/greetd /var/service/ || true

  if [ ! -L /var/service/greetd ]; then
    err "No se pudo crear /var/service/greetd"
  fi
  ok "greetd enlazado en /var/service"

  # runsvdir tarda hasta 5 s en crear supervise/
  i=0
  while [ "$i" -lt 40 ]; do
    [ -d /var/service/greetd/supervise ] && break
    i=$((i+1)); sleep 0.5
  done
  if [ -d /var/service/greetd/supervise ]; then
    info "Paso 3/4: arrancando greetd..."
    if pgrep -x greetd >/dev/null 2>&1; then
      # Ya habia un greetd vivo (instalacion anterior): se reinicia para
      # que relea /etc/greetd/config.toml y no queden dos peleando por tty1.
      info "greetd ya estaba en marcha: reiniciando para releer la config..."
      srun sv restart greetd || srun sv start greetd || true
    else
      srun sv start greetd || true
    fi
  else
    warn "runsvdir no ha recogido el servicio todavia (puede que no estes bajo runit)"
  fi

  # verificacion: el proceso tiene que estar vivo
  info "Paso 4/4: verificando que greetd sigue vivo..."
  i=0; GREETD_UP=0
  while [ "$i" -lt 40 ]; do
    if pgrep -x greetd >/dev/null 2>&1; then GREETD_UP=1; break; fi
    i=$((i+1)); sleep 0.5
  done

  echo
  info "Estado del servicio:"
  sudo sv status greetd 2>/dev/null || warn "sv no pudo consultar el estado"

  if [ "$GREETD_UP" -eq 1 ]; then
    ok "greetd esta CORRIENDO (PID: $(pgrep -x greetd | tr '\n' ' '))"
    info "Si estas en tty1 puede aparecer tuigreet ahora mismo. Es normal."
  else
    FINAL_ERROR=1
    warn "greetd NO arranco. Diagnostico:"
    [ -f /var/log/greetd/current ] && { echo "  --- /var/log/greetd/current ---"; sudo tail -n 20 /var/log/greetd/current; echo "  --------------------------------"; }
    echo "  Prueba manual:  sudo sv down greetd; sudo $GREETD_BIN -c /etc/greetd/config.toml"
    echo "  Revisa tambien: dbus/seatd arriba, tty1 libre (sudo /usr/local/sbin/dwl-enable-greetd)"
  fi
  fi   # <- fin del MODO ACTIVO (DEFERRED=0)

elif [ "$FAMILIA" = "artix" ] || [ "$FAMILIA" = "alpine" ] || [ "$FAMILIA" = "slackware" ]; then

  # --- 6e) Artix (OpenRC/runit/s6/dinit), Alpine OpenRC y Slackware rc.d ---
  native_configure_greetd || FINAL_ERROR=1

elif [ "$FAMILIA" = "devuan" ]; then

  # --- 6d) Devuan: sysvinit, OpenRC o runit segun el init activo ---
  devuan_configure_greetd || FINAL_ERROR=1

elif [ "$FAMILIA" = "gentoo" ] && [ "$INIT_SYS" = "openrc" ]; then

  # --- 6c) OpenRC (Gentoo) ---
  # El ebuild oficial de greetd instala la unidad de systemd, pero no un
  # script de OpenRC. Creamos uno propio con ruta absoluta y registro en /var/log.
  sudo tee /etc/init.d/greetd >/dev/null <<EOF
#!/sbin/openrc-run
description="greetd login manager"
supervisor=supervise-daemon
command="$GREETD_BIN"
command_args_foreground="-c /etc/greetd/config.toml"
pidfile="/run/greetd.pid"
output_log="/var/log/greetd.out.log"
error_log="/var/log/greetd.err.log"

depend() {
  after dbus elogind seatd
}
EOF
  sudo chmod 755 /etc/init.d/greetd
  ok "Script OpenRC creado en /etc/init.d/greetd"

  # Desactivar otros gestores solo en el proximo arranque. Si hay una sesion
  # activa no se detienen ahora: asi no se corta la sesion del usuario.
  for DMX in lightdm gdm gdm3 sddm xdm lxdm ly; do
    sudo rc-update del "$DMX" default >/dev/null 2>&1 || true
  done

  # En OpenRC el servicio se llama agetty.tty1 (no agetty-tty1 como en Void).
  # Gentoo OpenRC usa tty7: conservar agetty.tty1 evita el choque con inittab.
  if [ "$GREETD_VT" = "1" ]; then
    sudo rc-update del agetty.tty1 default >/dev/null 2>&1 || true
  else
    info "greetd usara tty$GREETD_VT; se conserva agetty.tty1"
  fi
  if [ "${IN_SESSION:-0}" -eq 1 ]; then
    warn "Sesion activa: greetd queda habilitado para el proximo arranque; no se detendra tu sesion actual."
    DEFERRED=1
  elif [ "$GREETD_VT" = "1" ]; then
    sudo rc-service agetty.tty1 stop >/dev/null 2>&1 || true
  fi

  if ! sudo rc-update add greetd default >/dev/null 2>&1; then
    # rc-update puede devolver error si ya estaba en el runlevel: solo es un
    # error real si despues sigue sin estar habilitado.
    if ! sudo rc-update show default 2>/dev/null | grep -q 'greetd'; then
      FINAL_ERROR=1
      warn "No se pudo habilitar greetd en el runlevel default de OpenRC"
    fi
  fi

  if [ "$DEFERRED" -eq 0 ]; then
    if sudo rc-service greetd status >/dev/null 2>&1; then
      sudo rc-service greetd restart >/dev/null 2>&1 || true
    else
      sudo rc-service greetd start >/dev/null 2>&1 || true
    fi
    sleep 2
    echo
    info "Estado del servicio OpenRC:"
    sudo rc-service greetd status 2>/dev/null || true
    if sudo rc-service greetd status >/dev/null 2>&1; then
      ok "greetd esta activo (OpenRC)"
    else
      FINAL_ERROR=1
      warn "greetd no esta activo. Revisa: sudo rc-status -a && sudo tail -n 30 /var/log/greetd.err.log"
      [ -f /var/log/greetd.err.log ] && sudo tail -n 20 /var/log/greetd.err.log
      [ -f /var/log/greetd.out.log ] && sudo tail -n 20 /var/log/greetd.out.log
    fi
  else
    ok "greetd habilitado; arrancara con el proximo reinicio"
  fi

else

  # --- 6b) systemd (Arch, Fedora, Debian y Gentoo con systemd) ---
  sudo mkdir -p /etc/systemd/system/greetd.service.d
  sudo tee /etc/systemd/system/greetd.service.d/10-wait-ready.conf >/dev/null <<INI
[Unit]
After=systemd-logind.service systemd-user-sessions.service systemd-udev-settle.service plymouth-quit-wait.service
Wants=systemd-logind.service
Conflicts=getty@tty1.service
INI
  sudo systemctl mask getty@tty1 2>/dev/null
  sudo systemctl set-default graphical.target 2>/dev/null
  # Otros gestores (lightdm/gdm/sddm) ocupan el alias display-manager.service: sin
  # desactivarlos, 'enable greetd' falla y al reiniciar vuelve el gestor viejo.
  # 'disable' (sin --now) no corta la sesion actual.
  for DMX in lightdm gdm gdm3 sddm xdm lxdm ly; do
    sudo systemctl disable "$DMX.service" >/dev/null 2>&1 || true
  done
  if ! sudo systemctl enable --force greetd.service >/dev/null 2>&1; then
    FINAL_ERROR=1
    warn "No se pudo habilitar greetd.service (prueba: sudo systemctl enable --force greetd.service)"
  fi
  if [ "${IN_SESSION:-0}" -eq 1 ]; then
    # Mismo criterio que en runit: no reiniciar el gestor de sesion
    # desde dentro de una sesion (mataria la sesion actual).
    warn "Sesion activa: greetd solo se HABILITA (sin restart). Arranca tras el reboot."
    DEFERRED=1
  else
    sudo systemctl enable --now greetd.service 2>/dev/null
    sudo systemctl restart greetd.service 2>/dev/null
    sleep 2
    echo
    info "Estado del servicio:"
    sudo systemctl status greetd.service --no-pager -l 2>/dev/null | head -n 12
    if systemctl is-active --quiet greetd.service; then
      ok "greetd esta activo (systemd)"
    else
      FINAL_ERROR=1
      warn "greetd no esta activo. Mira: journalctl -u greetd -b"
    fi
  fi
fi
else
  # El usuario eligio mantener su gestor: no se toca greetd ni los gestores actuales
  info "Login: greetd no se configura aqui (ver arriba)."
fi

# --- 9) Resumen final ---
hdr "INSTALACION COMPLETA"
printf "\n  %sUNICO PASO RESTANTE:%s\n\n" "$YEL$B" "$R"
printf "      %s%ssudo reboot%s\n\n" "$B" "$YEL" "$R"
if [ "$USE_GREETD" = 0 ]; then
  if [ -n "$DM_FOUND" ]; then
    echo " Mantienes tu gestor de sesion ($DM_FOUND): greetd no se ha tocado."
    echo " Al reiniciar entra con ese gestor y elige 'dwl' en el menu de sesion."
  else
    echo " greetd no se configuro (tuigreet no esta en tu distro) y no hay gestor de sesion."
    echo " Instala lightdm o gdm con el gestor de paquetes de tu distribucion para entrar a dwl."
  fi
  echo
elif [ "${GREETD_BOOT_ONLY:-0}" -eq 1 ]; then
  echo " Slackware: greetd quedo en rc.4.greetd -> rc.4.local (runlevel 4)."
  echo " No se ejecuto el script de control; reinicia para activarlo."
  echo
elif [ "${DEFERRED:-0}" -eq 1 ] && { [ "$FAMILIA" = "artix" ] || [ "$FAMILIA" = "alpine" ] || [ "$FAMILIA" = "slackware" ]; }; then
  echo " Modo seguro (sesion activa): no se ha detenido tu sesion actual."
  case "$INIT_SYS" in
    runit)
      echo "   * greetd quedo programado en /etc/runit/rc.local para el proximo arranque."
      echo "   * No se enlazo en el runlevel activo; puedes activarlo ahora con: sudo /usr/local/sbin/dwl-enable-greetd"
      ;;
    s6)
      echo "   * La definicion y el arranque por defecto quedan preparados con s6."
      echo "   * La definicion no se marco como habilitada antes de comprobar la sesion."
      echo "   * No se ejecuto 's6 live install' durante la sesion; revisa el estado tras reiniciar."
      ;;
    *) echo "   * greetd quedo habilitado para el proximo arranque con $INIT_SYS." ;;
  esac
  echo
elif [ "${DEFERRED:-0}" -eq 1 ] && [ "$FAMILIA" != "void" ]; then
  echo " Modo seguro (sesion activa): greetd queda habilitado y los otros gestores desactivados."
  echo " El cambio se aplica al reiniciar. No se ha tocado tu sesion actual."
  echo
elif [ "${DEFERRED:-0}" -eq 1 ]; then
  echo " Modo seguro (estabas dentro de una sesion):"
  echo "   * NO se ha tocado agetty ni /var/service para no matar tu sesion."
  echo "   * El cambio se aplica SOLO: al apagar (/etc/rc.shutdown) y,"
  echo "     por si acaso, al arrancar (/etc/rc.local), ambos llamando a"
  echo "     /usr/local/sbin/dwl-enable-greetd"
  echo "   * Al arrancar: agetty-tty1 fuera, greetd en tty1 -> tuigreet."
  echo
  echo " Si queres activarlo YA sin reiniciar, desde tty2+:"
  echo "     sudo /usr/local/sbin/dwl-enable-greetd"
  echo
else
  echo " greetd ya esta habilitado y verificado."
  echo " Tras reiniciar veras tuigreet directamente en tty$GREETD_VT."
fi
if [ "$USE_GREETD" = 1 ]; then
echo " Inicia sesion con tu usuario y entras a dwl."
echo
echo " Si NO aparece tuigreet tras el reboot:"
echo "   Void:  sudo sv status greetd"
echo "          sudo tail -n 30 /var/log/greetd/current"
echo "          sudo /usr/local/sbin/dwl-enable-greetd"
echo "   Devuan sysvinit: sudo service greetd status"
echo "   Devuan OpenRC:   sudo rc-service greetd status"
echo "   Devuan runit:    sudo sv status /etc/service/greetd"
echo "   Gentoo OpenRC:  sudo rc-service greetd status"
echo "                   sudo tail -n 30 /var/log/greetd.err.log"
echo "   Artix/Alpine OpenRC: sudo rc-service greetd status"
echo "   Artix runit:    sudo sv status /run/runit/service/greetd"
echo "   Artix s6:       sudo s6 live status greetd"
echo "   Artix dinit:    sudo dinitctl is-started greetd"
echo "   Slackware:      revisa /etc/rc.d/rc.4.local y /etc/inittab; reinicia en runlevel 4"
echo "   Arch, Fedora, Debian y Gentoo (systemd):  systemctl status greetd"
echo "          journalctl -u greetd -b"
if [ "$GREETD_VT" = "1" ]; then
  echo "   (recuerda: tty2..tty6 siguen con agetty, entra por ahi)"
else
  echo "   (greetd esta en tty$GREETD_VT; agetty.tty1 se conserva)"
fi
echo
fi
echo " Atajos:  Super+Enter terminal    Super+d menu"
echo "          Super+q cerrar          Super+w barra on/off"
echo "          Super+Shift+e salir de sesion"
line
[ "${FINAL_ERROR:-0}" -eq 1 ] && err "Revisa los errores de arriba antes de reiniciar."
ok "Instalacion v$VERSION completada. Realiza ${B}sudo reboot${R} para cargar todo sin problema."
# No se borra el directorio del instalador: puede contener cambios del usuario.
exit 0
