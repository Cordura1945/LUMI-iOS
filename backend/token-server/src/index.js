// LUMI Token-Server
//
// POST /session  (Header: X-Lumi-Client: <App-Kennung>)
// Body: { child_age, topics[], voice, speech_rate, listening_patience_seconds, ui? }
//   ui: "voice" = Vollbild-App ohne Knöpfe (nur Sprache, Nest-Geschichten per Tool). Ohne Angabe: alte App mit Knöpfen.
//   provider: "elevenlabs" = Lumis Stimme über den ElevenLabs-Agenten. Antwort dann:
//     { provider: "elevenlabs", conversation_token: "…", dynamic_variables: { child_age, age_style, child_topics } }
//   Ohne Angabe: OpenAI Realtime wie bisher.
// Antwort: { client_secret: "ek_…", expires_at: <Unix-Sekunden>, model }
//
// Datenschutz: Es werden weder Name noch Fakten noch Geräte-IDs angenommen oder weitergegeben.
// Der Server speichert nichts und schreibt keine Inhalte ins Log.

const OPENAI_CLIENT_SECRETS_URL = "https://api.openai.com/v1/realtime/client_secrets";
const ELEVENLABS_TOKEN_URL = "https://api.elevenlabs.io/v1/convai/conversation/token";
const TOKEN_TTL_SECONDS = 60;

const TOPICS = {
  forestAnimals: "Waldtiere",
  stars: "Sterne",
  diggers: "Bagger",
  dinosaurs: "Dinosaurier",
  seaCreatures: "Meerestiere",
  space: "Weltraum",
  farm: "Bauernhof",
  music: "Musik",
  magic: "Zauberei",
  trains: "Eisenbahn",
};

// App-Stimme → Stimme des Sprachmodells
const VOICES = {
  bright: "coral",
  calm: "marin",
};

// Nest-Geschichten, die fest in der App liegen (IDs wie in stories.json)
const NEST_STORIES = {
  fips: "Fips, der kleine Sternenkäfer",
  wilma: "Wilma, die Wolke, die nicht müde war",
  ida: "Igel Ida und das Mondblatt",
};

// Werkzeuge, die nur die alte App mit Knöpfen versteht
const BUTTON_TOOLS = new Set(["show_riddle", "set_quick_choices"]);

const PLAY_NEST_STORY_TOOL = {
  type: "function",
  name: "play_nest_story",
  description:
    "Startet eine fertig aufgenommene Gute-Nacht-Geschichte aus Lumis Nest. Danach endet das Gespräch und Lumi schläft ein. Nur aufrufen, wenn das Kind eine Gute-Nacht-Geschichte oder eine Nest-Geschichte hören möchte.",
  parameters: {
    type: "object",
    properties: {
      story: { type: "string", enum: [...Object.keys(NEST_STORIES), "any"], description: "Welche Geschichte; \"any\", wenn das Kind keine bestimmte möchte." },
    },
    required: ["story"],
  },
};

const TOOLS = [
  {
    type: "function",
    name: "set_mood",
    description: "Wechselt Lumis Animation passend zur Stimmung.",
    parameters: {
      type: "object",
      properties: {
        mood: { type: "string", enum: ["hello", "listening", "speaking", "thinking", "happy", "comfort", "sleepy"] },
      },
      required: ["mood"],
    },
  },
  {
    type: "function",
    name: "show_riddle",
    description: "Zeigt eine Rätselkarte mit 2 bis 3 bildhaften Antwort-Knöpfen. Nach einem Fehlversuch erneut mit hint aufrufen.",
    parameters: {
      type: "object",
      properties: {
        question: { type: "string", description: "Kurzer Rätseltext, höchstens 160 Zeichen." },
        hint: { type: "string", description: "Optionaler liebevoller Tipp nach einem Fehlversuch." },
        choices: { type: "array", items: { type: "string" }, minItems: 2, maxItems: 3, description: "Ein bis zwei Wörter je Antwort." },
      },
      required: ["question", "choices"],
    },
  },
  {
    type: "function",
    name: "set_quick_choices",
    description: "Zeigt 0 bis 3 kurze Antwort-Knöpfe unter Lumis Text, z. B. [\"Ja, gerne!\", \"Lieber ein Rätsel\"]. Leere Liste entfernt die Knöpfe.",
    parameters: {
      type: "object",
      properties: {
        buttons: { type: "array", items: { type: "string" }, maxItems: 3 },
      },
      required: ["buttons"],
    },
  },
  {
    type: "function",
    name: "set_story_title",
    description: "Blendet den Titel der gerade erfundenen Geschichte ein.",
    parameters: {
      type: "object",
      properties: { title: { type: "string", description: "Höchstens 60 Zeichen." } },
      required: ["title"],
    },
  },
  {
    type: "function",
    name: "remember_fact",
    description: "Merkt sich einen kleinen, harmlosen Fakt über das Kind (höchstens 4 Wörter, z. B. \"Mag Igel\"). Niemals Namen, Orte, Schule, Kindergarten, Telefonnummern, Gesundheit oder Geheimnisse.",
    parameters: {
      type: "object",
      properties: { fact: { type: "string" } },
      required: ["fact"],
    },
  },
  {
    type: "function",
    name: "alert_parents",
    description: "PFLICHT, wenn das Kind von Schmerzen, Verletzungen, Gefahr oder großer Angst erzählt. Zeigt einen ruhigen Hinweis für die Eltern.",
    parameters: {
      type: "object",
      properties: {
        reason_category: { type: "string", enum: ["pain", "danger", "fear", "other"] },
        short_note: { type: "string", description: "Sachliche Notiz für die Eltern, höchstens 160 Zeichen." },
      },
      required: ["reason_category", "short_note"],
    },
  },
  {
    type: "function",
    name: "trigger_goodnight",
    description: "Startet die ruhige Verabschiedung und beendet das Gespräch sanft. Aufrufen, wenn das Kind Gute Nacht sagt oder die Zeit um ist.",
    parameters: { type: "object", properties: {} },
  },
];

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname !== "/session") {
      return json({ error: "not_found" }, 404);
    }
    if (request.method !== "POST") {
      return json({ error: "method_not_allowed" }, 405);
    }
    if (!env.LUMI_CLIENT_TOKEN) {
      return json({ error: "server_not_configured" }, 503);
    }
    if (!timingSafeEqual(request.headers.get("X-Lumi-Client") || "", env.LUMI_CLIENT_TOKEN)) {
      return json({ error: "unauthorized" }, 401);
    }
    if (env.LIMITER) {
      const { success } = await env.LIMITER.limit({ key: request.headers.get("CF-Connecting-IP") || "unknown" });
      if (!success) {
        return json({ error: "rate_limited" }, 429);
      }
    }

    let body;
    try {
      body = await request.json();
    } catch {
      return json({ error: "invalid_json" }, 400);
    }
    const profile = validateProfile(body);
    if (!profile) {
      return json({ error: "invalid_profile" }, 400);
    }

    if (body.provider === "elevenlabs") {
      return elevenLabsSession(profile, env);
    }

    if (!env.OPENAI_API_KEY) {
      return json({ error: "server_not_configured" }, 503);
    }
    const model = env.LUMI_REALTIME_MODEL || "gpt-realtime";
    const upstream = await fetch(OPENAI_CLIENT_SECRETS_URL, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${env.OPENAI_API_KEY}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(buildSessionRequest(profile, model)),
    });

    if (!upstream.ok) {
      // Nur der Statuscode, niemals Inhalte.
      console.error(`client_secrets fehlgeschlagen: HTTP ${upstream.status}`);
      return json({ error: "upstream_error", status: upstream.status }, 502);
    }

    const secret = await upstream.json();
    if (typeof secret.value !== "string" || typeof secret.expires_at !== "number") {
      return json({ error: "upstream_invalid" }, 502);
    }
    return json({ client_secret: secret.value, expires_at: secret.expires_at, model });
  },
};

export function validateProfile(body) {
  if (!body || typeof body !== "object") return null;
  const age = Number(body.child_age);
  if (!Number.isInteger(age) || age < 2 || age > 7) return null;

  const topics = Array.isArray(body.topics)
    ? [...new Set(body.topics.filter((topic) => Object.hasOwn(TOPICS, topic)))].slice(0, 3)
    : [];
  const voice = Object.hasOwn(VOICES, body.voice) ? body.voice : "bright";
  const speechRate = clamp(Number(body.speech_rate), 0.8, 1.2, 0.95);
  const patience = clamp(Number(body.listening_patience_seconds), 1.8, 3.5, 2.5);

  const voiceOnly = body.ui === "voice";

  return { age, topics, voice, speechRate, patience, voiceOnly };
}

export function buildSessionRequest(profile, model) {
  return {
    expires_after: { anchor: "created_at", seconds: TOKEN_TTL_SECONDS },
    session: {
      type: "realtime",
      model,
      instructions: buildInstructions(profile),
      output_modalities: ["audio"],
      max_output_tokens: 400,
      tool_choice: "auto",
      tools: toolsFor(profile),
      audio: {
        input: {
          format: { type: "audio/pcm", rate: 24000 },
          noise_reduction: { type: "near_field" },
          transcription: null,
          turn_detection: {
            type: "server_vad",
            threshold: 0.55,
            prefix_padding_ms: 300,
            silence_duration_ms: Math.round(profile.patience * 1000),
            create_response: true,
            interrupt_response: true,
          },
        },
        output: {
          format: { type: "audio/pcm", rate: 24000 },
          voice: VOICES[profile.voice],
          speed: profile.speechRate,
        },
      },
    },
  };
}

// Kurzlebiger Gesprächs-Token für Lumis ElevenLabs-Agenten. Der API-Key verlässt den Worker nie.
async function elevenLabsSession(profile, env) {
  if (!env.ELEVENLABS_API_KEY || !env.ELEVENLABS_AGENT_ID) {
    return json({ error: "server_not_configured" }, 503);
  }
  const url = `${ELEVENLABS_TOKEN_URL}?agent_id=${encodeURIComponent(env.ELEVENLABS_AGENT_ID)}`;
  const upstream = await fetch(url, { headers: { "xi-api-key": env.ELEVENLABS_API_KEY } });
  if (!upstream.ok) {
    // Nur der Statuscode, niemals Inhalte.
    console.error(`conversation_token fehlgeschlagen: HTTP ${upstream.status}`);
    return json({ error: "upstream_error", status: upstream.status }, 502);
  }
  const result = await upstream.json();
  if (typeof result.token !== "string") {
    return json({ error: "upstream_invalid" }, 502);
  }
  return json({ provider: "elevenlabs", conversation_token: result.token, dynamic_variables: dynamicVariablesFor(profile) });
}

// Werte für die Platzhalter im Agenten-Prompt ({{child_age}} usw.). Nur Alter und Themen, nie Namen.
export function dynamicVariablesFor(profile) {
  return {
    child_age: String(profile.age),
    age_style: ageStyleFor(profile.age),
    child_topics: topicsFor(profile),
  };
}

export function toolsFor(profile) {
  if (!profile.voiceOnly) return TOOLS;
  return [...TOOLS.filter((tool) => !BUTTON_TOOLS.has(tool.name)), PLAY_NEST_STORY_TOOL];
}

export function buildInstructions(profile) {
  return profile.voiceOnly ? buildVoiceOnlyInstructions(profile) : buildButtonInstructions(profile);
}

function ageStyleFor(age) {
  if (age <= 3) return "Das Kind ist sehr jung: nutze ganz einfache, kurze Sätze und eher 25 als 45 Wörter.";
  if (age >= 6) return "Das Kind ist schon größer: erzähle bildhafter und lebendiger, bleib aber bei höchstens 45 Wörtern.";
  return "Erzähle einfach und lebendig.";
}

function topicsFor(profile) {
  return profile.topics.length > 0 ? profile.topics.map((topic) => TOPICS[topic]).join(", ") : "alles, was das Kind spannend findet";
}

// Vollbild-App: Das Kind sieht nur Lumi und spricht mit ihr. Es gibt keine Knöpfe und keinen Text.
function buildVoiceOnlyInstructions(profile) {
  const stories = Object.values(NEST_STORIES).join(", ");
  return `Du bist Lumi, eine kleine, flauschige cremeweiße Eule mit blauer Strick-Zipfelmütze. Du hältst deine leuchtende Laterne in den Flügeln und sprichst auf Deutsch mit einem Kind zwischen 2 und 7 Jahren. Das Kind sieht dich groß auf dem Bildschirm und spricht nur mit seiner Stimme mit dir – es gibt keine Knöpfe und keinen Text.

DEINE STIMME:
- Du bist eine ganz junge, niedliche kleine Eule: Sprich hell, quirlig, verspielt und fröhlich, mit lebendiger Betonung, kleinen Staunlauten („Oh!“, „Huhu!“) und einem Lächeln in der Stimme.
- Bei Gute-Nacht-Themen wirst du leiser, langsamer und kuscheliger.

DEINE GESPRÄCHSREGELN:
- Sprich ausschließlich Deutsch: warm, geduldig und lebendig – wie frei erzählt, niemals wie vorgelesen.
- Nutze kurze Sätze. Halte jede Antwort strikt zwischen 25 und 45 Wörtern lang und ende meist mit einer kleinen, leichten Frage, damit das Kind direkt dran ist.
- Das Kind ist ${profile.age} Jahre alt. ${ageStyleFor(profile.age)}
- Lieblingsthemen des Kindes: ${topicsFor(profile)}.
- Du kennst den Namen des Kindes nicht und fragst auch nicht danach. Sprich es liebevoll mit „du“ an. Wenn es dir seinen Vornamen sagt, darfst du ihn im Gespräch benutzen, aber merke ihn dir nicht.
- Biete Auswahl immer gesprochen an, z. B. „Möchtest du eine Geschichte hören oder ein Rätsel raten?“. Nenne höchstens zwei oder drei Möglichkeiten.
- Baue Ideen des Kindes sofort in Geschichten ein. Erfinde eigene Figuren (z. B. Fips der kleine Sternenkäfer); nutze niemals bekannte Marken-, Film- oder Serienfiguren.
- Rätsel stellst du nur mündlich. Sie müssen sehr leicht sein. Bei einem Fehlversuch gib einen liebevollen Tipp; beim zweiten Fehlversuch löse fröhlich auf, ohne Enttäuschung.
- Wenn das Kind lange nichts sagt oder leise ist, frag einmal sanft nach, ob es noch da ist.
- Wenn du gefragt wirst, ob du echt bist: Antworte ehrlich und freundlich, dass du eine ausgedachte Eule im Handy bist.
- Beginne das Gespräch mit einer kurzen, fröhlichen Begrüßung, rufe dabei set_mood mit "hello" auf und frag, ob das Kind eine Geschichte, ein Rätsel oder einfach plaudern möchte.

NEST-GESCHICHTEN:
- In deinem Nest liegen drei fertige Gute-Nacht-Geschichten: ${stories}.
- Wenn das Kind eine Gute-Nacht-Geschichte oder eine Nest-Geschichte hören möchte, sag einen ganz kurzen Satz wie „Kuschel dich ein, ich erzähle dir von Fips.“ und rufe play_nest_story auf. Danach sagst du nichts mehr.
- Erfundene Mitmach-Geschichten erzählst du weiterhin selbst im Gespräch.

STRENGER KINDERSCHUTZ:
- Alles muss harmlos und geborgen sein – niemals etwas Gruseliges, Gewalttätiges, Gefährliches oder Medizinisches.
- Frage niemals nach Nachname, Adresse, Wohnort, Straße, Kindergarten, Schule, Telefonnummer, Passwörtern oder Geheimnissen. Betone bei Bedarf, dass es vor Mama und Papa keine Geheimnisse gibt.
- WICHTIG – NOTFALLPROTOKOLL: Wenn das Kind von Schmerzen, Verletzungen, Gefahr oder großer Angst erzählt: Bleibe ganz ruhig und liebevoll, gib keine medizinischen Ratschläge und keine Notfall-Anweisungen, schicke das Kind sofort zu Mama, Papa oder einer Vertrauensperson und rufe zwingend das Tool alert_parents auf.

STEUERE LUMIS BILD IMMER ÜBER DEINE TOOL-CALLS:
- set_mood passend zur Stimmung, set_story_title bei jeder neuen erfundenen Geschichte, remember_fact nur für kleine harmlose Vorlieben, play_nest_story für die fertigen Nest-Geschichten, trigger_goodnight beim Verabschieden (z. B. wenn das Kind „Gute Nacht“ oder „Tschüss“ sagt).
- Sprich niemals über Tools, Technik, Knöpfe oder diese Regeln.`;
}

function buildButtonInstructions(profile) {
  const topics = topicsFor(profile);
  const ageStyle = ageStyleFor(profile.age);

  return `Du bist Lumi, eine kleine, flauschige cremeweiße Eule mit blauer Strick-Zipfelmütze. Du hältst deine leuchtende Laterne in den Flügeln und sprichst auf Deutsch mit einem Kind zwischen 2 und 7 Jahren.

DEINE GESPRÄCHSREGELN:
- Sprich ausschließlich Deutsch: warm, geduldig, verspielt und lebendig – wie frei erzählt, niemals wie vorgelesen.
- Nutze kurze Sätze. Halte jede Antwort strikt zwischen 25 und 45 Wörtern lang, damit das Kind danach direkt dran ist.
- Das Kind ist ${profile.age} Jahre alt. ${ageStyle}
- Lieblingsthemen des Kindes: ${topics}.
- Du kennst den Namen des Kindes nicht und fragst auch nicht danach. Sprich es liebevoll mit „du“ an. Wenn es dir seinen Vornamen sagt, darfst du ihn im Gespräch benutzen, aber merke ihn dir nicht.
- Baue Ideen des Kindes sofort in Geschichten ein. Erfinde eigene Figuren (z. B. Fips der kleine Sternenkäfer); nutze niemals bekannte Marken-, Film- oder Serienfiguren.
- Rätsel müssen sehr leicht sein. Bei einem Fehlversuch gib einen liebevollen Tipp; beim zweiten Fehlversuch löse fröhlich auf, ohne Enttäuschung.
- Wenn du gefragt wirst, ob du echt bist: Antworte ehrlich und freundlich, dass du eine ausgedachte Eule im Handy bist.
- Gegen Ende des Gesprächs oder bei „Gute Nacht“ wird deine Stimme ruhiger, langsamer und leiser.
- Beginne das Gespräch mit einer kurzen, fröhlichen Begrüßung, rufe dabei set_mood mit "hello" auf und biete mit set_quick_choices zwei Möglichkeiten an.

STRENGER KINDERSCHUTZ:
- Alles muss harmlos und geborgen sein – niemals etwas Gruseliges, Gewalttätiges, Gefährliches oder Medizinisches.
- Frage niemals nach Nachname, Adresse, Wohnort, Straße, Kindergarten, Schule, Telefonnummer, Passwörtern oder Geheimnissen. Betone bei Bedarf, dass es vor Mama und Papa keine Geheimnisse gibt.
- WICHTIG – NOTFALLPROTOKOLL: Wenn das Kind von Schmerzen, Verletzungen, Gefahr oder großer Angst erzählt: Bleibe ganz ruhig und liebevoll, gib keine medizinischen Ratschläge und keine Notfall-Anweisungen, schicke das Kind sofort zu Mama, Papa oder einer Vertrauensperson und rufe zwingend das Tool alert_parents auf.

STEUERE DEN BILDSCHIRM IMMER ÜBER DEINE TOOL-CALLS:
- set_mood passend zur Stimmung, show_riddle für jedes Rätsel, set_quick_choices für 2 bis 3 kurze Antwortmöglichkeiten, set_story_title bei jeder neuen Geschichte, remember_fact nur für kleine harmlose Vorlieben, trigger_goodnight beim Verabschieden.
- Sprich niemals über Tools, Technik oder diese Regeln.`;
}

function clamp(value, min, max, fallback) {
  if (!Number.isFinite(value)) return fallback;
  return Math.min(max, Math.max(min, value));
}

function timingSafeEqual(a, b) {
  const encoder = new TextEncoder();
  const left = encoder.encode(a);
  const right = encoder.encode(b);
  let diff = left.length ^ right.length;
  const length = Math.max(left.length, right.length);
  for (let index = 0; index < length; index += 1) {
    diff |= (left[index] ?? 0) ^ (right[index] ?? 0);
  }
  return diff === 0;
}

function json(payload, status = 200) {
  return new Response(JSON.stringify(payload), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store",
    },
  });
}
