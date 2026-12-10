import {execFileSync} from "node:child_process";
import {homedir} from "node:os";
import {join} from "node:path";

export function chromeCandidates(platform=process.platform,home=homedir()) {
  const names=["google-chrome","google-chrome-stable","chromium","chromium-browser"];
  if(platform==="darwin") {
    for(const root of ["/Applications",join(home,"Applications")]) {
      names.push(join(root,"Google Chrome.app","Contents","MacOS","Google Chrome"));
      names.push(join(root,"Chromium.app","Contents","MacOS","Chromium"));
      names.push(join(root,"Google Chrome for Testing.app","Contents","MacOS","Google Chrome for Testing"));
    }
  }
  return names;
}

function probe(path) {
  try {
    execFileSync(path,["--version"],{stdio:"ignore",timeout:5000});
    return true;
  } catch { return false; }
}

export function findChrome({override=process.env.CHROME_BIN,platform=process.platform,home=homedir(),available=probe}={}) {
  if(override) {
    if(available(override))return override;
    throw Error("CHROME_BIN is not executable: "+override);
  }
  const chrome=chromeCandidates(platform,home).find(available);
  if(chrome)return chrome;
  throw Error(platform==="darwin"
    ? 'Chrome not found. Install Google Chrome or set CHROME_BIN="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome".'
    : "Chrome not found. Install Chromium/Chrome or set CHROME_BIN to its executable.");
}
