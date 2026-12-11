// SPDX-License-Identifier: GPL-3.0-or-later
// Boot Bridge stroke letters: 14 units tall, stroke drawn by the caller
const G={
 B:{w:9,d:"M0,0V14M0,0H5A3.5,3.5 0 0 1 5,7H0M0,7H5.5A3.5,3.5 0 0 1 5.5,14H0"},
 O:{w:10,d:"M5,0A5,5 0 0 1 10,5V9A5,5 0 0 1 0,9V5A5,5 0 0 1 5,0Z"},
 T:{w:9,d:"M0,0H9M4.5,0V14"},
 R:{w:8.5,d:"M0,14V0H5A3.5,3.5 0 0 1 5,7H0M4.2,7L8.5,14"},
 I:{w:0,d:"M0,0V14"},
 D:{w:9,d:"M0,0H4A5,5 0 0 1 9,5V9A5,5 0 0 1 4,14H0Z"},
 G:{w:10,d:"M9.6,2.6A5,5 0 0 0 0,5V9A5,5 0 0 0 10,9V7.2H5.6"},
 E:{w:8,d:"M8,0H0V14H8M0,7H6.2"},
 A:{w:9,d:"M0,14L4.5,0L9,14M1.6,9H7.4"},
 N:{w:9,d:"M0,14V0L9,14V0"},
 M:{w:10,d:"M0,14V0L5,8L10,0V14"},
 L:{w:7.5,d:"M0,0V14H7.5"},
 Y:{w:9,d:"M0,0L4.5,7L9,0M4.5,7V14"},
 C:{w:9.6,d:"M9.6,2.6A5,5 0 0 0 0,5V9A5,5 0 0 0 9.6,11.4"},
 K:{w:8.5,d:"M0,0V14M8.5,0L0,8.5M3,5.6L8.5,14"},
 U:{w:9,d:"M0,0V9A4.5,4.5 0 0 0 9,9V0"},
 P:{w:8.5,d:"M0,14V0H5A3.5,3.5 0 0 1 5,7H0"},
 S:{w:9,d:"M8.6,2.2A4.6,3.4 0 0 0 0.4,3.6C0.4,8.2 8.8,5.8 8.8,10.4A4.6,3.6 0 0 1 0.2,11.8"},
 "1":{w:4,d:"M0,3.2L4,0V14"},
 " ":{w:4,d:""}
};
function word(t,x,y,s,sp){let o="",cx=x;for(const c of t){const g=G[c];if(g.d)o+=`<path d="${g.d}" transform="translate(${+cx.toFixed(2)},${y}) scale(${s})"/>`;cx+=(g.w+sp)*s;}return {svg:o,w:cx-x-sp*s};}
