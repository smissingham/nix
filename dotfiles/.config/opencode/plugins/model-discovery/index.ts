import { Model, Plugin, Provider } from "@opencode/plugin"

export default Plugin.define({
  id: "sm.model-discovery",
  async setup(ctx) {
    const providerID = Provider.ID.make("huggingface-endpoint")
    const baseURL = process.env.HF_IE_URL
    const apiKey = process.env.HF_IE_INFERENCE
    if (!baseURL || !apiKey) return
    try {
      const response = await fetch(`${baseURL.replace(/\/$/, "")}/models`, {
        headers: { Authorization: `Bearer ${apiKey}` },
        signal: AbortSignal.timeout(10000),
      })
      if (!response.ok) throw new Error(`HTTP ${response.status}`)
      const payload: unknown = await response.json()
      if (!payload || typeof payload !== "object" || !("data" in payload) || !Array.isArray(payload.data)) {
        throw new Error("Invalid model list")
      }

      const models = Object.fromEntries(payload.data.flatMap((model: unknown) => {
        if (!model || typeof model !== "object" || !("id" in model) || typeof model.id !== "string" || !model.id) {
          throw new Error("Invalid model ID")
        }
        if ("mode" in model && model.mode !== "chat") return []
        // ponytail: conservative limits when metadata is absent; override per model for larger contexts.
        const context = "max_input_tokens" in model && typeof model.max_input_tokens === "number" && Number.isFinite(model.max_input_tokens) && model.max_input_tokens >= 4
          ? model.max_input_tokens : 32768
        const output = "max_output_tokens" in model && typeof model.max_output_tokens === "number" && Number.isFinite(model.max_output_tokens) && model.max_output_tokens > 0
          ? model.max_output_tokens : 4096
        return [[model.id, {
          ...Model.Info.default(providerID, Model.ID.make(model.id)),
          limit: { context, output: Math.min(4096, output, Math.floor(context / 4)) },
        }]]
      }))
      if (!Object.keys(models).length) throw new Error("No chat models returned")
      // V2 applies explicit model configuration after these discovered source definitions.
      await ctx.provider.transform((editor) => {
        editor.models.set(providerID, Object.values(models))
      })
    } catch (error) {
      console.warn("huggingface-endpoint model discovery failed; retaining configured models:", error instanceof Error ? error.message : "Unknown error")
    }
  },
})
