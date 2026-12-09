const key = "bonus.highscore.v1";
export function loadBest(storage) {
  try { const n=Number(storage.getItem(key)); return Number.isSafeInteger(n)&&n>=0?n:0; } catch { return 0; }
}
export function saveBest(storage, previous, score) {
  const n = Math.max(previous, Number.isSafeInteger(score)&&score>=0?score:0);
  if(n>previous) { try { storage.setItem(key,String(n)); } catch {} }
  return n;
}
