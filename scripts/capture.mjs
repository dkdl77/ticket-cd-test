// Argo CD와 Flux 화면을 자동으로 캡처해 captures 폴더에 저장한다. AWS 계정 번호는 ACCOUNT로 가린다.
//   node scripts/capture.mjs login            Argo CD에 한 번만 직접 로그인한다 (비밀번호는 저장하지 않는다)
//   node scripts/capture.mjs t1 app           이름(t1)과 볼 화면(app)을 정해 두 도구를 함께 찍는다
// 볼 화면: app(전체 상태) resources(리소스 목록) image(이미지 버전) diff(Git과 다른 내용)
//          failure(실패 원인) history(배포 이력) sync(마지막 배포 결과)
import { chromium } from 'playwright-core'
import { mkdirSync, existsSync } from 'node:fs'

const ARGO = process.env.ARGO_URL ?? 'https://localhost:8080'
const FLUX = process.env.FLUX_URL ?? 'http://localhost:9080'
const STATE = '.browser/argocd.json'
const [name, view = 'app', fluxApp = 'ticket2-app'] = process.argv.slice(2)
const VIEWS = ['app', 'resources', 'image', 'diff', 'failure', 'history', 'sync']
if (!name || (name !== 'login' && !VIEWS.includes(view))) {
  console.error('사용법: node scripts/capture.mjs login  또는  node scripts/capture.mjs <이름> <' + VIEWS.join('|') + '> [Flux 이름]')
  process.exit(1)
}
const open = headless => chromium.launch(process.env.BROWSER_PATH
  ? { headless, executablePath: process.env.BROWSER_PATH } : { headless, channel: 'msedge' })

const loggedIn = page => page.evaluate(async () => {
  try { return (await (await fetch('/api/v1/session/userinfo')).json()).loggedIn === true } catch { return false }
})

if (name === 'login') {
  const b = await open(false)
  const ctx = await b.newContext({ ignoreHTTPSErrors: true })
  const page = await ctx.newPage()
  await page.goto(ARGO)
  console.log('열린 창에서 admin으로 로그인하세요. 로그인하면 자동으로 닫힙니다. (5분까지 기다림)')
  for (let i = 0; i < 300 && !(await loggedIn(page).catch(() => false)); i++) await new Promise(r => setTimeout(r, 1000))
  const ok = await loggedIn(page).catch(() => false)
  if (ok) { mkdirSync('.browser', { recursive: true }); await ctx.storageState({ path: STATE }) }
  await b.close()
  console.log(ok ? '로그인 확인. 이제 캡처할 수 있습니다' : '로그인하지 못했습니다')
  process.exit(ok ? 0 : 1)
}

// 화면의 12자리 숫자(AWS 계정 번호)를 가린다
const mask = page => page.evaluate(() => {
  const w = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT)
  for (let n = w.nextNode(); n; n = w.nextNode()) if (/\d{12}/.test(n.data)) n.data = n.data.replace(/(?<!\d)\d{12}(?!\d)/g, 'ACCOUNT')
  for (const e of document.querySelectorAll('input,textarea')) e.value = e.value.replace(/(?<!\d)\d{12}(?!\d)/g, 'ACCOUNT')
})
const shot = async (page, tool) => {
  await page.waitForTimeout(3000)
  await mask(page)
  if (await page.evaluate(() => /(?<!\d)\d{12}(?!\d)/.test(document.body.innerText))) throw new Error('계정 번호를 가리지 못해 저장하지 않았다')
  const path = `captures/${name}-${view}-${tool}.png`
  await page.screenshot({ path })
  console.log('저장', path)
}

mkdirSync('captures', { recursive: true })
const b = await open(true)
let failed = false
const viewport = { width: 1440, height: 1000 }

try {
  if (!existsSync(STATE)) throw new Error('먼저 node scripts/capture.mjs login 을 실행한다')
  const page = await (await b.newContext({ ignoreHTTPSErrors: true, viewport, storageState: STATE })).newPage()
  await page.goto(ARGO)
  if (!(await loggedIn(page))) throw new Error('로그인이 끝났다. node scripts/capture.mjs login 을 다시 실행한다')
  const node = (path, tab) => `&node=${encodeURIComponent(path + '/0')}${tab ? '&tab=' + tab : ''}`
  const pod = async bad => page.evaluate(async bad => {
    const t = await (await fetch('/api/v1/applications/ticket1/resource-tree')).json()
    const pods = (t.nodes ?? []).filter(n => n.kind === 'Pod' && n.name.startsWith('frontend-'))
    return (pods.find(n => bad ? n.health?.status !== 'Healthy' : n.health?.status === 'Healthy') ?? pods[0])?.name
  }, bad)
  let q = 'view=tree&resource='
  if (view === 'diff') q += node('argoproj.io/Application/argocd/ticket1', 'diff')
  if (view === 'image') q += node(`/Pod/ticket1/${await pod(false)}`)
  if (view === 'failure') q += node(`/Pod/ticket1/${await pod(true)}`)
  if (view === 'history') q += '&rollback=0'
  if (view === 'sync') q += '&operation=true'
  await page.goto(`${ARGO}/applications/argocd/ticket1?${q}`)
  if (view === 'diff') {
    const compact = page.getByText('Compact diff')
    await compact.waitFor({ timeout: 15000 }).catch(() => {})
    await compact.click({ timeout: 5000 }).catch(() => {})
    await page.waitForTimeout(500)
  }
  await shot(page, 'argocd')
} catch (e) { failed = true; console.error('Argo CD 캡처 실패:', e.message) }

try {
  const page = await (await b.newContext({ viewport })).newPage()
  const workload = ['image', 'diff', 'failure'].includes(view)
  await page.goto(FLUX + (workload ? '/workload/Deployment/ticket2/frontend' : `/resource/Kustomization/flux-system/${fluxApp}`))
  if (await page.getByText('Resource not found').waitFor({ timeout: 4000 }).then(() => true, () => false)) throw new Error('Flux 화면에서 대상을 찾지 못했다')
  const tab = { resources: 'Inventory', image: 'Specification', failure: 'Pods', history: 'History' }[view]
  if (tab) {
    const t = page.getByRole('button', { name: new RegExp('^' + tab) }).or(page.getByRole('tab', { name: new RegExp('^' + tab) })).first()
    await t.waitFor({ timeout: 15000 }); await t.click()
  }
  await shot(page, 'flux')
} catch (e) { failed = true; console.error('Flux 캡처 실패:', e.message) }
await b.close()
process.exit(failed ? 1 : 0)
