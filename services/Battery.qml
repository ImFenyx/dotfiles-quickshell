pragma Singleton

import Quickshell
import Quickshell.Services.UPower
import QtQuick
import qs.components

// Bateria (UPower). A heuristica 0..1 vs 0..100 vivia copiada 3x.
// Aviso de bateria baixa: um por limite (Config.batteryWarn) ao descer na
// bateria, pelo proprio daemon (notify-send -> toast, som, historico). Ligar o
// carregador zera.
// Em Config.batterySaver (5%) liga a economia, como o Android, no lugar do hibernar
// do UPower (system/etc/UPower/UPower.conf.d): perfil power-saver e brilho pela
// metade. Ao ligar o carregador volta o que a economia mexeu, so se o usuario nao
// tinha mexido de novo (o TLP ja troca o perfil sozinho com o carregador).
Singleton {
  id: root

  readonly property var dev: UPower.displayDevice
  // true = na bateria (usado p/ espacar tarefas periodicas)
  readonly property bool onBattery: UPower.onBattery === true
  readonly property bool present: dev !== null && dev.isPresent !== false
  readonly property int percent: {
    const p = dev ? dev.percentage : 0;
    return Math.round(p > 1 ? p : p * 100);
  }
  readonly property int chargeState: dev ? dev.state : 0
  readonly property bool charging: chargeState === 1 || chargeState === 4
  readonly property string tooltip: {
    const s = chargeState === 1 ? "carregando" : chargeState === 2 ? "descarregando" : chargeState === 4 ? "cheia" : "";
    return s === "" ? percent + "%" : percent + "% \u00b7 " + s;
  }

  property int warned: 101          // menor limite ja avisado nesta descarga
  onPercentChanged: {
    checkLow();
    saver();
  }
  // + perfil de energia do Hyprland (efeitos pesados so na tomada): hypr/modules/profile.lua
  onOnBatteryChanged: {
    checkLow();
    saver();
    Quickshell.execDetached(["hyprctl", "eval", "eco_profile()"]);
  }

  property bool saverOn: false
  property int saverBright: -1      // brilho (%) de antes da economia
  property int saverTo: -1          // brilho (%) que a economia pos

  function saver() {
    if (!present || Config.batterySaver <= 0)
      return;
    if (!onBattery) {
      if (!saverOn)
        return;
      saverOn = false;
      if (saverBright >= 0 && Brightness.pct >= 0 && Brightness.pct <= saverTo + 1)
        Brightness.step(saverBright + "%");
      if (Energy.profile === "power-saver")
        Energy.set("balanced");
      return;
    }
    if (saverOn || percent > Config.batterySaver)
      return;
    saverOn = true;
    Energy.set("power-saver");
    if (Brightness.pct >= 0) {
      saverBright = Brightness.pct;
      saverTo = Math.max(5, Math.round(Brightness.pct / 2));
      if (saverTo < saverBright)
        Brightness.step(saverTo + "%");
      else
        saverTo = saverBright;
    }
  }

  function checkLow() {
    if (!present || !onBattery) {
      warned = 101;
      return;
    }
    // so o menor limite cruzado (ex.: 25% -> 8% depois de suspender = 1 aviso)
    const hit = Config.batteryWarn.filter(t => percent <= t);
    if (hit.length === 0)
      return;
    const t = Math.min(...hit);
    if (t >= warned)
      return;
    warned = t;
    const crit = t <= 10;
    const eco = Config.batterySaver > 0 && percent <= Config.batterySaver;
    Quickshell.execDetached(["notify-send", "-a", "Bateria", "-u", crit ? "critical" : "normal", "-i", crit ? "battery-caution" : "battery-low", "Bateria baixa", percent + "% restantes: " + (eco ? "economia de energia ligada, conecte o carregador" : "conecte o carregador")]);
  }
}
