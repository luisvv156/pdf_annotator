import express from "express";
import cors from "cors";
import OpenAI from "openai";

const app = express();
app.use(cors());
app.use(express.json({ limit: "6mb" }));

// TODO: Pon tu API key de OpenAI en la variable de entorno OPENAI_API_KEY.
// Ejemplo Linux/macOS:
// export OPENAI_API_KEY="TU_API_KEY_AQUI"
const client = new OpenAI({
  apiKey: process.env.OPENAI_API_KEY,
});

function isOpenAiConfigured() {
  return Boolean(process.env.OPENAI_API_KEY && process.env.OPENAI_API_KEY.trim());
}

app.get("/health", (_req, res) => {
  res.json({
    ok: true,
    service: "pdf-annotator-ai-backend",
    openaiConfigured: isOpenAiConfigured(),
  });
});

app.post("/ai/book-insight", async (req, res) => {
  try {
    if (!isOpenAiConfigured()) {
      return res.status(500).json({
        error: "OPENAI_API_KEY is not configured on the server.",
      });
    }

    const payload = normalizePayload(req.body ?? {});
    if (!payload.book.title) {
      return res.status(400).json({ error: "Missing book title." });
    }

    const prompt = buildBookInsightPrompt(payload);
    const response = await client.responses.create({
      model: "gpt-5",
      input: prompt,
      text: {
        format: {
          type: "json_schema",
          name: "book_insight",
          schema: {
            type: "object",
            additionalProperties: false,
            properties: {
              headline: { type: "string" },
              overview: { type: "string" },
              diagnosis: { type: "string" },
              suggestedCategory: { type: "string" },
              profileLabel: { type: "string" },
              readinessLabel: { type: "string" },
              confidenceScore: { type: "number" },
              studyScore: { type: "number" },
              tags: {
                type: "array",
                items: { type: "string" },
              },
              strengths: {
                type: "array",
                items: { type: "string" },
              },
              risks: {
                type: "array",
                items: { type: "string" },
              },
              studyPrompts: {
                type: "array",
                items: { type: "string" },
              },
              evidence: {
                type: "array",
                items: {
                  type: "object",
                  additionalProperties: false,
                  properties: {
                    title: { type: "string" },
                    snippet: { type: "string" },
                    sourceLabel: { type: "string" }
                  },
                  required: ["title", "snippet", "sourceLabel"]
                }
              },
              actionPlan: {
                type: "array",
                items: {
                  type: "object",
                  additionalProperties: false,
                  properties: {
                    title: { type: "string" },
                    detail: { type: "string" },
                    priority: { type: "string" }
                  },
                  required: ["title", "detail", "priority"]
                }
              }
            },
            required: [
              "headline",
              "overview",
              "diagnosis",
              "suggestedCategory",
              "profileLabel",
              "readinessLabel",
              "confidenceScore",
              "studyScore",
              "tags",
              "strengths",
              "risks",
              "studyPrompts",
              "evidence",
              "actionPlan"
            ]
          }
        }
      }
    });

    const output =
      response.output_text ??
      response.output?.[0]?.content?.find((item) => item.type === "output_text")
        ?.text ??
      "{}";

    return res.json(JSON.parse(output));
  } catch (error) {
    console.error("AI backend error:", error);
    return res.status(500).json({
      error: "Failed to generate remote insight.",
    });
  }
});

function normalizePayload(body) {
  return {
    book: {
      title: String(body?.book?.title ?? "").trim(),
      category: String(body?.book?.category ?? "General").trim(),
      currentPage: Number(body?.book?.currentPage ?? 1),
      totalPages: Number(body?.book?.totalPages ?? 0),
      isFavorite: Boolean(body?.book?.isFavorite ?? false),
    },
    extractedText: String(body?.extractedText ?? "").trim(),
    annotations: Array.isArray(body?.annotations) ? body.annotations : [],
  };
}

function buildBookInsightPrompt(payload) {
  const annotationsText = payload.annotations
    .slice(0, 8)
    .map((item, index) => {
      const page = item?.page ?? "?";
      const type = item?.type ?? "unknown";
      const selectedText = String(item?.selectedText ?? "").trim();
      const note = String(item?.note ?? "").trim();
      return `Annotation ${index + 1} | page ${page} | type ${type}\nSelected: ${selectedText}\nNote: ${note}`;
    })
    .join("\n\n");

  const extractedText = payload.extractedText.slice(0, 14000);

  return [
    {
      role: "system",
      content: [
        {
          type: "input_text",
          text:
            "Eres un analista profesional de documentos PDF. Responde en espanol claro, compacto y ejecutivo. No inventes datos. No uses relleno. Si falta evidencia, dilo de forma breve.",
        },
      ],
    },
    {
      role: "user",
      content: [
        {
          type: "input_text",
          text: `
Genera un diagnostico profesional para este documento.

Documento:
- Titulo: ${payload.book.title}
- Categoria actual: ${payload.book.category}
- Pagina actual: ${payload.book.currentPage}
- Total paginas: ${payload.book.totalPages}
- Favorito: ${payload.book.isFavorite ? "si" : "no"}

Texto extraido:
${extractedText || "Sin texto extraido"}

Anotaciones:
${annotationsText || "Sin anotaciones"}

Reglas:
- headline: maximo 6 palabras
- overview: maximo 24 palabras
- diagnosis: maximo 22 palabras
- suggestedCategory: una sola categoria
- profileLabel: maximo 3 palabras
- readinessLabel: maximo 3 palabras
- confidenceScore y studyScore: de 0 a 100
- tags: maximo 4
- strengths: maximo 3, breves
- risks: maximo 3, breves
- studyPrompts: maximo 3, breves
- evidence: maximo 3
- actionPlan: maximo 3
- priority solo puede ser Alta, Media o Baja
          `.trim(),
        },
      ],
    },
  ];
}

const port = Number(process.env.PORT || 3000);
app.listen(port, () => {
  console.log(`AI backend running on port ${port}`);
});
