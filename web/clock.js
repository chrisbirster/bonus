// Fixed simulation clock. Retain one-shot key edges until a step consumes them.
export function makeClock(update, step = 1/120, maxSteps = 12) {
  let last, accumulator = 0, edges = 0;
  return {
    reset() { last = undefined; accumulator = 0; edges = 0; },
    clearEdges() { edges = 0; },
    tick(now, held, pressed) {
      edges |= pressed;
      if (last === undefined) { last = now; return 0; }
      accumulator += Math.max(0, Math.min((now-last)/1000, step*maxSteps));
      last = now;
      let n = 0;
      while (accumulator + 1e-10 >= step && n < maxSteps) {
        update(step,held | edges);
        edges = 0;
        accumulator -= step;
        n++;
      }
      return n;
    }
  };
}
