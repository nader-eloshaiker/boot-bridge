// SPDX-License-Identifier: GPL-3.0-or-later
// Boot Bridge mark, 64 x 36 units: suspension bridge (blue), power symbol in the cable's dip (amber)
const BL="#7aa2f7",AM="#f5a524";
function mark(){
  const r=5.2,cy=9.5,f=v=>+v.toFixed(2);
  return `<g stroke="${BL}" stroke-width="2.6"><path d="M0,30H64"/><path d="M16,6V36M48,6V36"/>
  <path d="M1,28Q10,24 16,6Q32,30 48,6Q54,24 63,28"/><path d="M22,15.5V30M42,15.5V30" stroke-width="2"/></g>
  <g stroke="${AM}" stroke-width="2.6"><path d="M${f(32-r*0.62)},${f(cy-r*0.78)}A${r},${r} 0 1 0 ${f(32+r*0.62)},${f(cy-r*0.78)}"/><path d="M32,${f(cy-r-2.2)}V${f(cy-1)}"/></g>`;
}
