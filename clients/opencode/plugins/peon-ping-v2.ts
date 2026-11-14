// Plugin do opencode 2.x: sons do peon-ping. O adaptador oficial (adapters/opencode/peon-ping.ts, do
// Homebrew) usa a API de plugins v1, que a 2.x recusa ("Plugin must export a default definition with an id
// and an effect or setup function"). Este manda ao peon.sh o mesmo JSON do oficial, a partir dos eventos v2:
//   session.created (sem parentID)  → SessionStart
//   session.execution.started       → UserPromptSubmit
//   session.execution.succeeded     → Stop
//   session.execution.failed        → PostToolUseFailure
//   permission.asked                → PermissionRequest
// Subsessões (subagentes) são ignoradas, como no oficial. PEON_OC_DEBUG=<arquivo> grava cada evento recebido.
import { spawn } from "node:child_process"
import * as fs from "node:fs"
import * as os from "node:os"
import * as path from "node:path"

const PEON_SH = path.join(os.homedir(), ".claude", "hooks", "peon-ping", "peon.sh")
const HOOK_FOR: Record<string, string> = {
  "session.created": "SessionStart",
  "session.execution.started": "UserPromptSubmit",
  "session.execution.succeeded": "Stop",
  "session.execution.failed": "PostToolUseFailure",
  "permission.asked": "PermissionRequest",
}

export default {
  id: "lucas.peon-ping-v2",
  async setup(ctx: any) {
    if (!fs.existsSync(PEON_SH)) throw new Error(`[peon-ping-v2] ${PEON_SH} não existe: instale o peon-ping`)
    const cwd = ctx.location.directory
    const sessionId = `oc-${Date.now()}`
    const subagents = new Set<string>()
    const debugFile = process.env.PEON_OC_DEBUG

    const firePeon = (hook: string) => {
      if (debugFile) fs.appendFileSync(debugFile, `fire ${hook}\n`)
      // detached: o peon.sh do Stop chega junto com o fim da execução e, preso ao grupo de processos do
      // opencode, morria antes de rodar (medido em 2026-11-14: UserPromptSubmit chegava, Stop não)
      const proc = spawn("bash", [PEON_SH], { stdio: ["pipe", "ignore", "ignore"], detached: true })
      proc.on("error", (error) => console.error(`[peon-ping-v2] falha ao rodar o peon.sh: ${error.message}`))
      proc.stdin.end(
        JSON.stringify({ hook_event_name: hook, notification_type: "", cwd, session_id: sessionId, permission_mode: "", source: "opencode" }),
      )
      proc.unref()
    }

    const controller = new AbortController()
    const listen = async () => {
      for await (const event of ctx.event.subscribe({ types: Object.keys(HOOK_FOR), signal: controller.signal })) {
        if (debugFile) fs.appendFileSync(debugFile, JSON.stringify(event) + "\n")
        const data = event.data ?? event.properties ?? {}
        const info = data.info ?? data.session ?? data
        if (event.type === "session.created" && info?.parentID) {
          subagents.add(info.id)
          continue
        }
        if (subagents.has(data.sessionID)) continue
        firePeon(HOOK_FOR[event.type])
      }
    }
    listen().catch((error) => {
      if (!controller.signal.aborted) console.error(`[peon-ping-v2] parou de ouvir eventos: ${error}`)
    })
    return () => controller.abort()
  },
}
