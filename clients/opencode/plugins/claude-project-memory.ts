// Plugin do opencode 2.x: injeta no prompt de sistema a pasta e o índice da memória do Claude Code do
// projeto atual (~/.claude/projects/<pasta>/memory/MEMORY.md). Gravar é com o comando memoria-gravar
// (regras no MEMORIA.md, que entra pelo "instructions" em qualquer pasta): ele acha a pasta sozinho. O "instructions" do opencode.json não varia por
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
  return path.join(PROJECTS, key, "memory")
}

export default {
  id: "lucas.claude-project-memory",
  async setup(ctx: any) {
    const memoryDir = memoryDirFor(ctx.location.directory)
    if (!memoryDir) return
    await ctx.session.hook("context", (event: any) => {
      // Lido a cada pedido: o Claude Code (ou este próprio agente) pode ter mudado a memória na sessão
      const indexPath = path.join(memoryDir, "MEMORY.md")
      // Pasta ausente: dizer que está certo e que o comando cria. Pedindo "crie a pasta", o flint copiou o
      // caminho errado em 2 de 3 testes (15/11) e passou 400 s procurando; o memoria-gravar tirou isso dele.
      const index = fs.existsSync(indexPath)
        ? fs.readFileSync(indexPath, "utf8")
        : "Ainda não há notas deste projeto. Não procure a pasta: o memoria-gravar a cria na primeira nota."
      event.system.push({
        type: "text",
        text: [
          "# Memória deste projeto",
          "",
          `Pasta: ${memoryDir}/. As notas citadas no índice abaixo ficam nela; leia esse caminho direto,`,
          "sem procurar em outras pastas. Para gravar, atualizar ou apagar, use o comando memoria-gravar.",
          "",
          index,
        ].join("\n"),
      })
    })
  },
}
