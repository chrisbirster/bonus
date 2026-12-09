// Synthesized original effects, no external audio assets or dependencies.
export function createAudio() {
  let context, master, noise, snow, filter, muted = false, volume = .25;
  function unlock() {
    try {
      if (!context) {
        const Audio = globalThis.AudioContext || globalThis.webkitAudioContext;
        if (!Audio) return;
        context = new Audio();
        master = context.createGain(); master.gain.value = muted ? 0 : volume; master.connect(context.destination);
        const buffer = context.createBuffer(1, context.sampleRate, context.sampleRate);
        const samples = buffer.getChannelData(0);
        let seed = 0x12345678;
        for (let i=0;i<samples.length;i++) { seed = (Math.imul(seed,1664525)+1013904223)>>>0; samples[i] = seed/2147483648-1; }
        noise = context.createBufferSource(); noise.buffer = buffer; noise.loop = true;
        filter = context.createBiquadFilter(); filter.type = "lowpass"; filter.frequency.value = 650;
        snow = context.createGain(); snow.gain.value = 0;
        noise.connect(filter).connect(snow).connect(master); noise.start();
      }
      if (context.state === "suspended") context.resume().catch(()=>{});
    } catch {}
  }
  function tone(start,end,duration,amp,type="sine",delay=0) {
    if (!context || context.state !== "running") return;
    const t = context.currentTime+delay, osc = context.createOscillator(), gain = context.createGain();
    osc.type = type; osc.frequency.setValueAtTime(start,t); osc.frequency.exponentialRampToValueAtTime(end,t+duration);
    gain.gain.setValueAtTime(.001,t); gain.gain.linearRampToValueAtTime(amp,t+.01); gain.gain.exponentialRampToValueAtTime(.001,t+duration);
    osc.connect(gain).connect(master); osc.start(t); osc.stop(t+duration+.01);
    osc.onended=()=>{osc.disconnect();gain.disconnect();};
  }
  return {
    unlock,
    setMuted(v) { muted=Boolean(v); if(master) master.gain.setTargetAtTime(muted?0:volume,context.currentTime,.02); },
    setVolume(v) { volume=Math.max(0,Math.min(1,Number(v)||0)); if(master) master.gain.setTargetAtTime(muted?0:volume,context.currentTime,.02); },
    riding(active,steer=0) { if(!snow)return; snow.gain.setTargetAtTime(active ? .045+Math.abs(steer)*.10 : 0,context.currentTime,.04); filter.frequency.setTargetAtTime(650+Math.abs(steer)*1000,context.currentTime,.06); },
    events(bits) {
      if(bits&1) tone(210,520,.14,.18,"triangle");
      if(bits&2) tone(110,45,.13,.24,"triangle");
      if(bits&4) tone(95,28,.32,.35,"sawtooth");
      if(bits&8) tone(520,780,.18,.16,"triangle");
      if(bits&16) { tone(440,440,.16,.18); tone(554,554,.16,.18,"sine",.12); tone(659,659,.23,.18,"sine",.24); }
    }
  };
}
