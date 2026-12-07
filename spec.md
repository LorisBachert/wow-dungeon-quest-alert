# Entwicklungsauftrag: DungeonQuestAlert – WoW Forever 1.12.1

## 1. Projektbeschreibung

Entwickle ein eigenständiges World-of-Warcraft-Addon namens **DungeonQuestAlert** für WoW Forever (Vanilla 1.12.1).

Das Addon soll den Spieler automatisch darauf aufmerksam machen, wenn er sich in der Nähe eines NPCs befindet, der eine noch nicht angenommene Dungeon-Quest anbietet.

Die Benachrichtigung soll sowohl über ein Bildschirm-Popup als auch über einen akustischen Signalton erfolgen.

Das Ziel ist, dass der Spieler beim Erkunden der Spielwelt keine Dungeon-Questgeber mehr übersieht.

## 2. Zielplattform

- Spiel: WoW Forever
- Client-Version: Vanilla 1.12.1
- Programmiersprache: Lua
- Addon-Architektur: Klassisches WoW-Addon-System
- Keine Abhängigkeit von modernen WoW-API-Funktionen aus Retail oder späteren Erweiterungen.
- Das Addon muss mit der alten Interface- und Lua-Version von WoW 1.12.1 kompatibel sein.

**Wichtig:** Verwende ausschließlich Funktionen und Events, die tatsächlich in WoW 1.12.1 verfügbar sind.

## 3. Kernfunktionen

### 3.1 Dungeon-Quest-Datenbank

Erstelle eine umfangreiche Datenbank aller bekannten Dungeon-Quests aus Vanilla WoW.

Für jede Quest sollen möglichst folgende Informationen hinterlegt werden:

- Quest-ID, sofern verfügbar
- Questname
- Name des Questgebers
- NPC-ID, sofern verfügbar
- Zugehörige Dungeon-Instanz
- Zugehörige Zone
- Koordinaten des Questgebers
- Mindestlevel und empfohlenes Level
- Allianz-, Horde- oder fraktionsneutrale Quest
- Voraussetzungen und Vorquests, sofern bekannt

Die Datenbank soll erweiterbar aufgebaut sein, damit später weitere Quests ergänzt werden können.

Berücksichtige sämtliche Vanilla-Dungeons, beispielsweise:

- Ragefire Chasm
- Wailing Caverns
- The Deadmines
- Shadowfang Keep
- Blackfathom Deeps
- The Stockade
- Gnomeregan
- Razorfen Kraul
- Scarlet Monastery
- Razorfen Downs
- Uldaman
- Zul'Farrak
- Maraudon
- Blackrock Depths
- Blackrock Spire
- Dire Maul
- Stratholme
- Scholomance
- Lower Blackrock Spire
- Upper Blackrock Spire

Vermeide doppelte Quest-Einträge.

### 3.2 Automatische NPC-Erkennung

Das Addon soll möglichst automatisch erkennen, wenn sich der Spieler einem NPC nähert, der eine Dungeon-Quest anbietet.

Dabei muss berücksichtigt werden:

- Aktuelle Position des Spielers
- Position bekannter Questgeber
- Entfernung zwischen Spieler und Questgeber
- Aktuelle Zone
- Bereits angenommene Quests
- Bereits abgeschlossene Quests
- Fraktionszugehörigkeit

Wichtige technische Anforderung:

Die WoW-1.12.1-API bietet möglicherweise keine Möglichkeit, beliebige NPCs in der Welt samt Koordinaten automatisch auszulesen.

Untersuche deshalb zunächst genau, welche Informationen die Vanilla-API tatsächlich bereitstellt.

Erfinde keine API-Funktionen und verwende keine Funktionen aus späteren WoW-Versionen.

Falls eine automatische Erkennung nicht direkt möglich ist, entwickle eine robuste Alternative auf Basis einer lokalen NPC-Datenbank und der verfügbaren Spielerpositions- und Zielinformationen.

Dokumentiere klar, welche Erkennungsfunktionen technisch möglich sind und welche Einschränkungen bestehen.

### 3.3 Popup-Benachrichtigung

Wenn sich der Spieler innerhalb der definierten Reichweite eines Dungeon-Questgebers befindet, soll ein gut sichtbares Popup erscheinen.

Beispiel:

**DUNGEON-QUEST ENTDECKT!**

Quest: The Missing Diplomat  
Questgeber: Beispiel-NPC  
Dungeon: The Stockade  
Entfernung: ca. 25 Meter

Das Popup soll:

- Gut sichtbar sein
- Den Questnamen anzeigen
- Den Namen des NPCs anzeigen
- Den zugehörigen Dungeon anzeigen
- Die ungefähre Entfernung anzeigen, sofern verfügbar
- Nach einigen Sekunden automatisch verschwinden
- Nicht permanent erneut erscheinen, solange der Spieler beim selben NPC bleibt

### 3.4 Akustische Benachrichtigung

Zusätzlich zum Popup soll ein Signalton abgespielt werden.

Anforderungen:

- Deutlich hörbarer Hinweis
- Keine permanente Wiederholung
- Pro Questgeber nur eine Benachrichtigung innerhalb eines konfigurierbaren Zeitraums
- Sound unabhängig vom Popup aktivierbar
- Möglichkeit, den Sound komplett zu deaktivieren

Verwende nur Soundfunktionen, die mit WoW 1.12.1 kompatibel sind.

### 3.5 Entfernung und Erkennungsradius

Standardmäßig soll eine Warnung innerhalb eines Radius von 40 Metern erfolgen.

Konfigurierbare Werte:

- 10 Meter
- 20 Meter
- 30 Meter
- 40 Meter
- 50 Meter
- 100 Meter

Die Entfernungsmessung darf nur dann als exakt bezeichnet werden, wenn die API dies tatsächlich ermöglicht.

Andernfalls soll die Erkennung über die verfügbaren Positionsinformationen erfolgen und die Genauigkeit entsprechend dokumentiert werden.

### 3.6 Quest-Status

Das Addon soll nach Möglichkeit unterscheiden zwischen:

- Quest noch nicht angenommen
- Quest bereits angenommen
- Quest abgeschlossen
- Quest aufgrund fehlender Voraussetzungen nicht verfügbar
- Quest für die eigene Fraktion nicht verfügbar

Bereits angenommene oder abgeschlossene Quests sollen standardmäßig keine erneute Warnung auslösen.

### 3.7 Konfigurationsmenü

Implementiere ein einfaches Einstellungsmenü.

Folgende Einstellungen sollen verfügbar sein:

- Addon aktivieren/deaktivieren
- Popup aktivieren/deaktivieren
- Sound aktivieren/deaktivieren
- Erkennungsradius einstellen
- Wiederholungsintervall einstellen
- Dungeon-Quests nach Fraktion filtern
- Debug-Modus aktivieren

Einstellungen sollen dauerhaft gespeichert werden.

Verwende dafür die in WoW 1.12.1 verfügbare SavedVariables-Funktionalität.

## 4. Technische Architektur

Strukturiere das Addon modular.

Vorgeschlagene Dateien:

DungeonQuestAlert/
- DungeonQuestAlert.toc
- Core.lua
- QuestDatabase.lua
- NPCScanner.lua
- QuestTracker.lua
- AlertManager.lua
- SoundManager.lua
- Config.lua
- Utils.lua

Die genaue Struktur darf angepasst werden, sofern sie sinnvoll ist.

Jede Datei soll eine klar abgegrenzte Aufgabe haben.

Vermeide unnötige Performance-Belastung und häufige Aktualisierungsschleifen.

## 5. Besondere Anforderungen an WoW 1.12.1

Dies ist ein besonders wichtiger Punkt.

Vor der eigentlichen Implementierung:

1. Analysiere die WoW-1.12.1-API.
2. Ermittle alle relevanten Events und Funktionen.
3. Prüfe, welche Möglichkeiten zur NPC-Erkennung bestehen.
4. Prüfe, ob Questgeber über Target-, Mouseover- oder andere Informationen identifiziert werden können.
5. Prüfe, ob Koordinaten und Entfernungen zuverlässig ermittelt werden können.
6. Stelle sicher, dass keine moderne API verwendet wird, die es in Vanilla nicht gibt.

Das Addon darf keine Funktionen voraussetzen, die erst in späteren WoW-Versionen eingeführt wurden.

Wenn eine Funktion nicht zuverlässig umsetzbar ist, erkläre das und implementiere eine sinnvolle Alternative.

## 6. Performance und Stabilität

- Keine unnötigen permanenten Schleifen.
- Keine unnötigen API-Abfragen.
- Keine Lua-Fehler bei fehlenden NPC- oder Questdaten.
- Keine mehrfachen Popups für denselben NPC.
- Saubere Behandlung von Zonenwechseln.
- Saubere Behandlung von Ladebildschirmen.
- Keine Konflikte mit anderen Quest-Addons.
- Möglichst geringe CPU- und Speichernutzung.

## 7. Entwicklungsprozess

Arbeite in folgenden Schritten:

**Phase 1: Machbarkeitsanalyse**

Untersuche die WoW-1.12.1-API und erkläre, wie die automatische NPC-Erkennung realisiert werden kann.

Identifiziere technische Einschränkungen, bevor du mit der Implementierung beginnst.

**Phase 2: Grundgerüst**

Erstelle die Addon-Struktur, die TOC-Datei und die grundlegenden Lua-Module.

**Phase 3: Quest-Datenbank**

Erstelle die Vanilla-Dungeon-Quest-Datenbank mit möglichst vollständigen Informationen.

**Phase 4: Erkennungssystem**

Implementiere die NPC-Erkennung auf Basis der tatsächlich verfügbaren API-Funktionen.

**Phase 5: Benachrichtigungen**

Implementiere Popup und Sound.

**Phase 6: Konfiguration**

Implementiere die Einstellungsoberfläche und dauerhafte Speicherung.

**Phase 7: Tests**

Prüfe sämtliche Dateien auf Syntaxfehler und API-Inkompatibilitäten.

Teste insbesondere:

- Spieler nähert sich einem Questgeber.
- Spieler hat die Quest bereits angenommen.
- Spieler hat die Quest bereits abgeschlossen.
- Spieler wechselt die Zone.
- Spieler deaktiviert den Sound.
- Spieler deaktiviert das Popup.
- Spieler nähert sich mehreren Questgebern.
- Spieler verlässt den Erkennungsradius und nähert sich erneut.

## 8. Gewünschtes Endergebnis

Ich möchte ein vollständig funktionsfähiges Addon erhalten.

Liefere:

1. Alle benötigten Lua-Dateien.
2. Die vollständige TOC-Datei.
3. Eine vollständige Quest-Datenbank.
4. Eine Installationsanleitung.
5. Eine Bedienungsanleitung.
6. Eine Erklärung der technischen Einschränkungen.
7. Eine ZIP-Datei mit der fertigen Addon-Struktur.

Das Addon soll nach dem Entpacken direkt in den Ordner:

World of Warcraft/Interface/AddOns/

kopiert werden können.

## 9. Wichtigste Priorität

Die wichtigste Funktion ist nicht eine schöne Oberfläche, sondern eine möglichst zuverlässige automatische Warnung vor Dungeon-Questgebern.

Ich möchte nicht ständig die Questkarte oder eine Datenbank kontrollieren müssen.

Das Addon soll mich beim normalen Erkunden der Welt automatisch darauf aufmerksam machen, wenn ich mich einem NPC nähere, der eine noch nicht angenommene Dungeon-Quest anbietet.

**Bitte beginne mit Phase 1 (Machbarkeitsanalyse). Erstelle nicht sofort Code, bevor du die technischen Einschränkungen der WoW-1.12.1-API gründlich untersucht hast.**

## 10. Language Requirements – English Only

The entire DungeonQuestAlert addon must be developed in English.

This is a strict requirement.

All user-facing content and development materials must be written in English, including:

- All popup notifications
- All configuration menus
- All option names and descriptions
- All buttons and tooltips
- All error messages
- All debug messages
- All in-game notifications
- All Lua source code comments
- All documentation
- Installation and usage instructions

Examples of notification text:

- "DUNGEON QUEST DETECTED!"
- "Quest Available Nearby"
- "Quest Giver:"
- "Dungeon:"
- "Distance:"
- "Quest Already Accepted"
- "Quest Already Completed"

Do not use German words, German labels, or mixed-language text anywhere in the addon.

The addon name must remain **DungeonQuestAlert**.

Use clear, consistent English terminology throughout the entire project.