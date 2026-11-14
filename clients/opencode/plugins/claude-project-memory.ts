// Plugin do opencode 2.x: injeta no prompt de sistema o índice da memória do Claude Code do projeto atual
// (~/.claude/projects/<pasta>/memory/MEMORY.md). O "instructions" do opencode.json não varia por
// diretório, por isso a memória de projeto vem por aqui; a memória geral (pasta do $HOME) já entra pelo
// "instructions" e é pulada. O nome da pasta segue a regra do Claude Code: todo caractere que não é
// letra ou dígito vira "-" (/Users/lucas/git/site.x → -Users-lucas-git-site-x).
//
// Formato v2 (https://opencode.ai/v2/docs/build/plugins/migrate-v1): default export com id e setup(ctx).
// É um objeto simples, sem Plugin.define, porque o pacote @opencode/plugin não está instalado; o loader
// só exige que o default tenha id e uma função setup.
import * as fs from "node:fs"
import * as os from "node:os"
import * as path from "node:path"

const PROJECTS = path.join(os.homedir(), ".claude", "projects")
const encode = (dir: string) => dir.replace(/[^A-Za-z0-9]/g, "-")

function memoryDirFor(directory: string): string | undefined {
  const key = encode(directory)
  if (key === encode(os.homedir())) return undefined
  const dir = path.join(PROJECTS, key, "memory")
  return fs.existsSync(path.join(dir, "MEMORY.md")) ? dir : undefined
}

export default {
  id: "lucas.claude-project-memory",
  async setup(ctx: any) {
    const memoryDir = memoryDirFor(ctx.location.directory)
    if (!memoryDir) return
    await ctx.session.hook("context", (event: any) => {
      // Lido a cada pedido: o Claude Code pode ter atualizado a memória durante a sessão
      const index = fs.readFileSync(path.join(memoryDir, "MEMORY.md"), "utf8")
      event.system.push({
        type: "text",
        text: [
          "# Memória do Claude Code para este projeto",
          "",
          `As notas citadas abaixo ficam em ${memoryDir}/. Leia esse caminho direto, sem procurar em`,
          "outras pastas. Só leia: não crie, edite nem apague arquivos ali, porque quem escreve na memória é o Claude Code.",
          "",
          index,
        ].join("\n"),
      })
    })
  },
}
