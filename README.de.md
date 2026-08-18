# nemo.setup

[![Bash](https://img.shields.io/badge/Language-Bash-4EAA25?logo=gnu-bash&logoColor=white)](https://www.gnu.org/software/bash/)
[![Platform: Linux](https://img.shields.io/badge/Platform-Linux-FCC624?logo=linux&logoColor=black)](https://www.linux.org/)

[English version](README.md)

## Inhaltsverzeichnis

- [Über](#über)
- [Unterstützte Distributionen](#unterstützte-distributionen)
- [Anforderungen](#anforderungen)
- [Installation](#installation)
- [Funktionsweise](#funktionsweise)
- [Sicherheit und Idempotenz](#sicherheit-und-idempotenz)
- [Einschränkungen](#einschränkungen)
- [Quellenangaben](#quellenangaben)

## Über

`nemo.setup` ist ein Bash-Skript, das den Nemo-Dateimanager unter Linux installiert und als Standard-Dateimanager konfiguriert. Das Skript arbeitet mit mehreren Desktop-Umgebungen und Linux-Distributionen zusammen und stellt sicher, dass Nemo als Standard-Handler für verzeichnisbezogene Dateivorgänge eingerichtet wird.

Das Skript:
- erkennt den Paketmanager des Systems (`rpm-ostree`, `apt-get`, `dnf`, `pacman` oder `zypper`) und nutzt ihn
- installiert Nemo, falls noch nicht geschehen
- setzt Nemo über `xdg-mime` als Standard-Dateimanager
- konfiguriert Desktop-Umgebungs-spezifische Verknüpfungen, um Nemo beim Klick auf „Dateimanager öffnen" oder die Home-Verknüpfung der DE zu starten

## Unterstützte Distributionen

Das Skript unterstützt jede Linux-Distribution mit einem dieser Paketmanager:

- **Atomare/Unveränderliche Fedora-Varianten** (`rpm-ostree`) — Fedora Silverblue, Kinoite, Bazzite, uCore und weitere `rpm-ostree`-basierte Systeme
- **Debian/Ubuntu** (`apt-get`)
- **Fedora/RHEL** (`dnf`)
- **Arch/Manjaro** (`pacman`)
- **openSUSE** (`zypper`)

Das Skript prüft zunächst auf `rpm-ostree`, daher nutzt das Skript auf atomaren Fedora-Varianten (wo sowohl `rpm-ostree` als auch `dnf` existieren können) korrekt `rpm-ostree` statt `dnf` zur Paketinstallation.

Andere Paketmanager (wie `yum`, `apk`) werden derzeit nicht unterstützt.

## Anforderungen

- Bash 4.0 oder später
- `sudo`-Zugriff für die Paketinstallation
- `xdg-mime` (normalerweise standardmäßig auf Desktop-Linux-Systemen verfügbar)
- einer der unterstützten Paketmanager

## Installation

Das Repository klonen oder herunterladen und das Skript ausführen:

```bash
./install.sh
```

Das Skript ist interaktiv und für die Nutzung auf lokalen Systemen konzipiert. Das Skript nicht als root ausführen; es wird intern `sudo` aufrufen, wenn es für die Paketinstallation erforderlich ist.

Das Skript ist idempotent: es ist sicher, es mehrmals auszuführen. Es prüft vor Änderungen, ob Nemo bereits installiert ist und ob es bereits als Standard-Dateimanager eingerichtet ist, und überspringt diese Schritte bei Bedarf.

## Funktionsweise

Das Skript ist ausführlich und erklärend. Es protokolliert nicht nur die Aktionen, die es durchführt, sondern erklärt auch, *warum* jeder Schritt stattfindet — etwa, warum `rpm-ostree` auf atomaren Systemen vor `dnf` gewählt wird, warum Nemo auf diesen Systemen erst nach dem Neustart nutzbar ist, oder warum eine Einstellung unverändert gelassen wird, weil es sich um einen benutzerdefinierten Wert handelt. Es protokolliert auch die Werte vor und nach jeder Konfigurationsänderung (`xdg-mime`-Standard, XFCE-helpers.rc, gsettings-Werte), nicht nur die Bestätigung, dass eine Änderung vorgenommen wurde.

### Standard-Dateimanager (alle Desktops)

Das Skript setzt Nemo über `xdg-mime` als Standard-Handler für `inode/directory` (MIME-Typ für Ordner/Verzeichnisse) ein. Dies ist der Standardmechanismus, den die meisten Desktop-Umgebungen für die Auswahl des Dateimanagers respektieren.

### Atomare/Unveränderliche Distributionen (rpm-ostree)

Auf atomaren Fedora-Varianten (Silverblue, Kinoite, Bazzite, uCore und ähnliche `rpm-ostree`-basierte Systeme) lagert `rpm-ostree install` das Nemo-Paket auf ein neues ostree-Deployment. Das bedeutet, dass Nemo unmittelbar nach der Installation **nicht** in der laufenden Sitzung verfügbar ist — nur nach einem Neustart in das neue Deployment.

Das Skript führt beim Erkennen von `rpm-ostree` folgende Schritte aus:

1. `rpm-ostree install -y nemo` wird ausgeführt, um Nemo auf ein neues Deployment zu lagern
2. Erklärt wird, warum Nemo noch nicht nutzbar ist: Das Paket ging in ein neues, nicht aktives Deployment ein, statt auf das derzeit gestartete Dateisystem
3. Es wird mitgeteilt, dass das neue Deployment bereits bereitgestellt ist und keinen weiteren `rpm-ostree`-Befehl benötigt (es wird beim nächsten Start automatisch ausgewählt; optional können `rpm-ostree status` in einem Terminal ausführen, um zu bestätigen, dass es ausstehend ist)
4. Konkrete Neustartanleitungen werden gegeben: Das Neustartmenü der Desktop-Umgebung nutzen, oder `systemctl reboot` in einem Terminal ausführen
5. `./install.sh` wird angewiesen, nach dem erneuten Anmelden erneut auszuführen — dies ist sicher und erwartet, da `nemo` dann in `PATH` vorhanden ist und das Skript die Installation überspringt und direkt zum Setzen von Nemo als Standard-Dateimanager und zum Konfigurieren von Desktop-spezifischen Verknüpfungen übergeht
6. Das Skript beendet sich sauber mit Status 0 (dies ist erwartete Erfüllung, kein Fehler)

### XFCE

Unter XFCE aktualisiert das Skript `~/.config/xfce4/helpers.rc`, um `FileManager=nemo.desktop` zu setzen. Diese Einstellung wird von der Verknüpfung „Dateimanager öffnen" von XFCE verwendet (die `exo-open --launch FileManager` ausführt). Das Skript erstellt das Verzeichnis und die Datei bei Bedarf und bewahrt alle anderen Einstellungen.

**Hinweis:** Diese XFCE-Integration wurde nach den dokumentierten `helpers.rc`-Format von XFCE implementiert, wurde aber noch nicht durchgehend auf einem aktiven XFCE-System getestet.

### GNOME, Cinnamon, MATE, Unity, Budgie

Auf diesen Desktops nutzt das Skript `gsettings` mit dynamischer Schema- und Schlüsselerkennung. Es sucht nach einer Standard-Dateimanager-Einstellung und setzt diese — falls vorhanden und der aktuelle Wert leer oder ein bekannter Dateimanager ist — auf Nemo. Es prüft auch einen media-keys-Schlüssel `home`: Falls dieser Schlüssel einen Befehl (keine Tastaturzuordnung) startet, wendet das Skript die gleiche Logik an.

**Hinweis:** Unter GNOME wurde in der Entwicklungsumgebung überprüft, dass das Skript korrekt erkennt, dass kein default-file-manager-Schema vorhanden ist (GNOME vertraut völlig auf `mimeapps.list`/`xdg-mime`) und dass der media-keys-Schlüssel `home` eine Tastaturzuordnung ist (kein Befehl), sodass keine `gsettings`-Änderungen vorgenommen werden. Cinnamon und MATE wurden noch nicht auf aktiven Systemen getestet.

### GNOME Shell Dock/Favorites

Das alleinige `xdg-mime`-Standard-Setting hat keinen Einfluss auf GNOME Shells Dock/Taskbar (die „Favorites"-Liste). Das Dock heftet Apps anhand ihrer Desktop-Datei-ID direkt an und startet diese genaue ID unabhängig vom `inode/directory`-MIME-Standard. Wenn ein anderer Dateimanager bereits im Dock angeheftet ist und Nemo nicht, ersetzt das Skript ihn an Ort und Stelle durch `nemo.desktop`, wobei seine Position und alle anderen angehefteten Apps erhalten bleiben.

Dieser Mechanismus funktioniert nur, wenn:
- Das Schema `org.gnome.shell` und sein Schlüssel `favorite-apps` auf dem System erkannt werden (basierend auf dem Schema selbst, nicht auf Desktop-Umgebungs-Labels, sodass es spezifisch auf GNOME Shell angewendet wird)
- Genau ein erkannter Dateimanager-Eintrag angeheftet ist (wenn null oder mehr als einer gefunden wird, lässt das Skript das Dock unverändert, statt zu raten)
- Nemo nicht bereits angeheftet ist

**Hinweis:** Dieser GNOME Shell Dock-Favorite-Austausch wurde durchgehend in der Entwicklungsumgebung überprüft (Fedora Silverblue, GNOME Shell): `org.gnome.Nautilus.desktop` wurde bestätigt angeheftet mit `nemo.desktop` abwesend, und nach dem Ausführen des Skripts wurde bestätigt zu `nemo.desktop` ausgetauscht.

### KDE Plasma

Unter KDE stützt sich das Skript auf die oben gesetzte `xdg-mime`-Standardeinstellung und protokolliert einen Hinweis, dass möglicherweise erforderlich ist, Nemo manuell unter **System Settings > Default Applications** zu überprüfen oder einzurichten, falls KDE es nicht automatisch erkennt.

**Hinweis:** Das Skript schreibt keine KDE-spezifischen Konfigurationsdateien.

### Andere Desktop-Umgebungen

Bei nicht erkannten Desktop-Umgebungen stützt sich das Skript auf die `xdg-mime`-Standardeinstellung und protokolliert eine entsprechende Nachricht.

### Die „Files"-Namenskollision

Nemos upstream `.desktop`-Datei ist mit `Name=Files` absichtlich so ausgestattet — Nemo wurde als Drop-in-Nautilus-/„Files"-Ersatz für Cinnamon gebaut. Auf einem System, auf dem sowohl Nautilus als auch Nemo nebeneinander installiert sind (nicht Nemos typisches Zieldeployment, aber möglich, wenn Nemo auf ein Standard-GNOME-System gelagert wird), werden beide Anwendungen im Anwendungsmenü und in Suchergebnissen mit dem Label „Files" angezeigt, unterscheidbar nur nach Symbol.

Am Ende einer erfolgreichen Installation prüft das Skript die tatsächlich installierte `nemo.desktop`-Datei und prüft — wenn ihr `Name=`-Feld `Files` lautet — auch, ob eine kollidierend benannte Datei `org.gnome.Nautilus.desktop` oder `nautilus.desktop` mit dem gleichen Label vorhanden ist. Nur wenn beide bestätigt sind, protokolliert es einen Hinweis, der dies erklärt, und schlägt vor, Nemo über `nemo` in einem Terminal oder durch das Öffnen eines Ordners direkt zu starten, um zu bestätigen, welche Anwendung gestartet wird.

Die Umbenennung von Nemo weg vom Label „Files" wurde erwogen, aber absichtlich nicht implementiert — die Position des Projekts ist, Nemos offizielle Branding unverändert zu lassen und stattdessen den zugrunde liegenden Benutzerfehler zu beheben (die Dock-Icon-Verbesserung im obigen Abschnitt GNOME Shell Dock/Favorites).

## Sicherheit und Idempotenz

**Sicher zu wiederholen:** Das Skript prüft den aktuellen Zustand vor Änderungen. Es überspringt die Installation, wenn Nemo bereits in `PATH` ist, überspringt das Setzen der Standardeinstellung, wenn Nemo bereits Standard ist, und überspringt Desktop-spezifische Konfiguration, wenn diese bereits angewendet ist oder die erforderlichen Einstellungen nicht überprüft werden können.

**Überprüfung vor dem Schreiben:** Das Skript überschreibt einen Konfigurationswert nur, wenn dieser als bekannter Dateimanager erkannt wird. Unbekannte oder benutzerdefinierte Werte werden unverändert belassen, mit einer Protokollmeldung zur Erklärung.

**Benötigt keine Root-Berechtigung:** Das Skript nicht als root ausführen. Es wird intern `sudo` für die Paketinstallation aufrufen. Das Ausführen als normaler Benutzer ist der richtige Ansatz.

**Nutzt temporäre Dateien sicher:** Datei-Updates (wie die `helpers.rc`-Änderung unter XFCE) nutzen temporäre Dateien und atomare Verschiebungen mit Bereinigung beim Beenden über Shell-Traps.

## Einschränkungen

- **Überprüft auf atomarem Fedora + GNOME:** Das Skript wurde durchgehend auf Fedora Silverblue mit GNOME Shell ausgeführt und bestätigt, dass der `rpm-ostree`-Installationsfluss, der Neustart-Neustart-Re-run, das `xdg-mime`-Standard-Setting und der GNOME Shell Dock-Favorite-Austausch alle korrekt funktionieren. Die Kollisionserkennung `Name=Files` wurde auch live in dieser Umgebung überprüft.
- **Ungeprüft auf anderen Systemen:** Die XFCE-, KDE-, Cinnamon- und MATE-Branches sind nach ihren dokumentierten Konfigurationsformaten implementiert und wurden syntax-geprüft, wurden aber nicht durchgehend auf aktiven Systemen dieser Typen ausgeführt.
- **Distributionsspezifische Paketnamen:** Dieses Skript setzt voraus, dass das Nemo-Paket in allen unterstützten Paketmanagern `nemo` heißt. Wenn die Distribution es anders benennt oder packt, schlägt das Skript fehl.
- **Desktop-Erkennung:** Die Erkennung der Desktop-Umgebung stützt sich auf die Umgebungsvariablen `$XDG_CURRENT_DESKTOP` und `$DESKTOP_SESSION`. Wenn die DE diese nicht korrekt setzt, kann sie möglicherweise nicht erkannt werden.

## Quellenangaben

Dieses Projekt nutzt:

- **Bash** — für Skriptausführung und Befehlsausführung
- **xdg-mime** — zum Setzen von Standard-MIME-Typ-Zuordnungen
- **gsettings** — zum Prüfen und Konfigurieren von Dateimanager-Einstellungen für GNOME/Cinnamon/MATE/Unity/Budgie
- **xfce4-helpers** — für die Dateimanager-Konfiguration von XFCE
- **Nemo** — der ausgezeichnete Dateimanager vom Cinnamon-Projekt
