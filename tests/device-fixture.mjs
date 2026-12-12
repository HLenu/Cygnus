// SPDX-License-Identifier: MIT
// Run on the development machine, paired with hdc rport tcp:18943 tcp:18943.
import { createServer } from 'node:http'

let documents = 0
const image = '<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48"><circle cx="24" cy="24" r="22" fill="#18926d"/></svg>'

createServer((req, res) => {
  const path = req.url.split('?')[0]
  res.setHeader('Cache-Control', 'no-store')
  if (path === '/check') {
    const p = new URL(req.url, 'http://127.0.0.1').searchParams
    console.log('CYGNUS', p.get('at'), 'hidden=' + p.get('hidden'), 'script=' + p.get('script'),
      'style=' + p.get('style'), 'visit=' + p.get('visit'), 'ua=' + req.headers['user-agent'])
    res.writeHead(204).end()
  } else if (path === '/read') {
    const visit = ++documents
    console.log('Reading test document', visit)
    res.setHeader('Content-Type', 'text/html; charset=UTF-8')
    res.end(`<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>阅读测试 · ${visit}</title>
<style>
body{margin:0;font:20px system-ui;background:#f8f7f2;color:#19364a}
header{position:sticky;top:0;padding:18px 6%;background:#dcebea}
section{padding:6vh 6%;height:32vh;border-bottom:1px solid #b3c7cc}
input{font:inherit;border:1px solid #b3c7cc;border-radius:9px;padding:8px}
</style>
<header>Cygnus　文档 ${visit}　<span id="offset">0</span> px</header>
<section>输入测试文字，切换侧栏或沉浸模式后检查是否保留。<p><input placeholder="仅供测试" autocomplete="off"></section>
${Array.from({length:16},(_,i)=>'<section>第 '+(i+1)+' 段</section>').join('')}
<script>addEventListener('scroll',()=>document.querySelector('#offset').textContent=Math.round(scrollY))</script>`)
  } else if (path.endsWith('.svg')) {
    console.log('CYGNUS resource', path)
    res.setHeader('Content-Type', 'image/svg+xml')
    res.end(image)
  } else if (path === '/' || path === '/next') {
    res.setHeader('Content-Type', 'text/html; charset=UTF-8')
    res.end(`<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Cygnus · ${path === '/' ? 'Test' : 'Next'}</title>
<style>body{font:22px system-ui;margin:6% auto;max-width:840px;color:#184a41}a{color:#107256}</style>
<h1>Cygnus · ArkWeb</h1><p class="ad-banner">AD BANNER</p><p id="style">Styles</p>
<img src="/green.svg" alt="Green"><img src="/cygnus-ad.svg" alt="Blocked">
<video preload="none" src="/clip.mp4"></video><audio preload="none" src="/song.mp3"></audio>
<p id="result"></p><a href="/next">Next page</a>
<script>
const visits = 1 + Number(localStorage.getItem('fixture') || 0)
localStorage.setItem('fixture', String(visits))
function report() {
  const hidden = getComputedStyle(document.querySelector('.ad-banner')).display === 'none'
  const script = document.documentElement.dataset.cygnus || 'off'
  const style = getComputedStyle(document.querySelector('#style')).display
  const query = new URLSearchParams({at: location.pathname, hidden, script, style, visit: visits})
  document.querySelector('#result').textContent = query.toString()
  fetch('/check?' + query).catch(() => {})
}
setTimeout(report, 800)
</script>`)
  } else res.writeHead(404).end()
}).listen(18943, '127.0.0.1', () => console.log('Cygnus fixture listening on 127.0.0.1:18943'))
