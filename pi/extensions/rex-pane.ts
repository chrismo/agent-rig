import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";

// Naming rules live in bin/rex-pane-name, shared with the Claude hooks.
export default function (pi: ExtensionAPI) {
  async function namePane(name: string | undefined, ctx: ExtensionContext) {
    if (!process.env.REX_BLOCK || ctx.mode !== "tui") return;
    try {
      await pi.exec("rex-pane-name", [name ?? ""], { cwd: ctx.cwd, timeout: 3000 });
    } catch {}
  }

  pi.on("session_start", async (_event, ctx) => namePane(pi.getSessionName(), ctx));
  pi.on("session_info_changed", async (event, ctx) => namePane(event.name, ctx));
  // Other shutdown reasons are followed by a session_start that relabels.
  pi.on("session_shutdown", async (event, ctx) => {
    if (event.reason === "quit") await namePane(undefined, ctx);
  });
}
