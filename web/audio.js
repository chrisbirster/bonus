// The recording contains isolated carve and flight cues separated by silence.
export function createAudio() {
  let context, master, muted = false, volume = .25, turn = 0;
  const buffers = new Map();
  async function load(name) {
    try {
      const res = await fetch("./assets/audio/" + name + ".wav");
      if (res.ok) buffers.set(name, await context.decodeAudioData(await res.arrayBuffer()));
    } catch { /* Silent playback if a sample is unavailable. */ }
  }
  function unlock() {
    try {
      if (!context) {
        const Audio = globalThis.AudioContext || globalThis.webkitAudioContext;
        if (!Audio) return;
        context = new Audio();
        master = context.createGain();
        master.gain.value = muted ? 0 : volume;
        master.connect(context.destination);
        load("carve");
        load("air");
      }
      if (context.state === "suspended") context.resume().catch(()=>{});
    } catch {}
  }
  function play(name) {
    if (!buffers.has(name) || context.state !== "running" || muted) return;
    const source = context.createBufferSource();
    source.buffer = buffers.get(name);
    source.connect(master);
    source.onended = () => source.disconnect();
    source.start();
  }
  return {
    unlock,
    setMuted(v) { muted=Boolean(v); if(master) master.gain.setTargetAtTime(muted?0:volume,context.currentTime,.02); },
    setVolume(v) { volume=Math.max(0,Math.min(1,Number(v)||0)); if(master) master.gain.setTargetAtTime(muted?0:volume,context.currentTime,.02); },
    riding(active,steer=0) {
      const next = active && Math.abs(steer) > .55 ? Math.sign(steer) : 0;
      if (next && next !== turn) play("carve");
      turn = next;
    },
    events(bits) { if (bits & 1) play("air"); }
  };
}
