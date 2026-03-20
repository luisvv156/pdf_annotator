# AI Backend

Backend minimo para conectar la app Flutter con GPT usando OpenAI.

## 1. Instalar dependencias

```bash
cd backend
npm install
```

## 2. Configurar la API

```bash
# TODO: pon aqui tu API key de OpenAI
export OPENAI_API_KEY="TU_API_KEY_AQUI"
```

## 3. Iniciar el backend

```bash
cd backend
npm run dev
```

## 4. Configurar la app Flutter

En [ai_backend_config.dart](/home/leo156/pdf_annotator/lib/services/ai_backend_config.dart):

```dart
// TODO: opcion 1: poner aqui la URL publica de tu backend
static const String _fallbackBaseUrl = 'https://tu-backend.onrender.com';
```

O compilar la APK sin tocar codigo:

```bash
flutter build apk --dart-define=AI_BACKEND_URL=https://tu-backend.onrender.com
```

## Endpoint actual

- `POST /ai/book-insight`

## Flujo

1. Flutter genera insight local.
2. Si `baseUrl` esta configurada, intenta pedir insight remoto.
3. Si el backend responde bien, la app reemplaza campos locales por los de GPT.
4. Si el backend falla, la app sigue usando la IA local.

## Deploy en Render

1. Sube este repo a GitHub.
2. En Render crea un nuevo `Blueprint` o `Web Service`.
3. Si usas Blueprint, Render detecta [render.yaml](/home/leo156/pdf_annotator/backend/render.yaml).
4. Configura la variable `OPENAI_API_KEY` en Render.
5. Cuando termine el deploy, Render te dara una URL tipo:

```txt
https://pdf-annotator-ai-backend.onrender.com
```

6. Usa esa URL en la app.

## Probar backend publicado

Abre:

```txt
https://TU_BACKEND/health
```

Debe responder algo como:

```json
{
  "ok": true,
  "service": "pdf-annotator-ai-backend",
  "openaiConfigured": true
}
```
