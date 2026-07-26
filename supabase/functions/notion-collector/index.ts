const ROOT_DATABASE_ID = "3768d020-f54e-8067-940a-c6a23ea933a1";
const DATA_SOURCE_IDS = new Set([
  "3768d020-f54e-80b2-bb6d-000bcf0ec06f",
  "3778d020-f54e-8011-a224-000be7c7d4db",
  "3a28d020-f54e-8038-8a44-000b7d4758e8",
]);
const NOTION_VERSION = "2026-03-11";

type Snapshot = {
  data_source_id: string;
  page_id: string;
  observed_at: string;
  payload: Record<string, unknown>;
};

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8" },
  });
}

function acceptedSecrets(): string[] {
  const values = [Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")];
  const configured = Deno.env.get("SUPABASE_SECRET_KEYS");
  if (configured) {
    try {
      const parsed = JSON.parse(configured) as Record<string, string>;
      values.push(...Object.values(parsed));
    } catch {
      return values.filter((value): value is string => Boolean(value));
    }
  }
  return values.filter((value): value is string => Boolean(value));
}

function serviceAuthorized(request: Request): boolean {
  const candidate = request.headers.get("apikey");
  return Boolean(candidate && acceptedSecrets().includes(candidate));
}

function canonicalJson(value: unknown): string {
  if (Array.isArray(value)) return `[${value.map(canonicalJson).join(",")}]`;
  if (value && typeof value === "object") {
    const entries = Object.entries(value as Record<string, unknown>)
      .sort(([left], [right]) => left < right ? -1 : left > right ? 1 : 0)
      .map(([key, child]) => `${JSON.stringify(key)}:${canonicalJson(child)}`);
    return `{${entries.join(",")}}`;
  }
  return JSON.stringify(value);
}

async function sha256Hex(bytes: Uint8Array<ArrayBuffer>): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(digest), (value) => value.toString(16).padStart(2, "0")).join("");
}

async function notionRequest(path: string, init: RequestInit = {}): Promise<Record<string, unknown>> {
  const token = Deno.env.get("NOTION_TOKEN");
  if (!token) throw new Error("NOTION_TOKEN is not configured");
  const response = await fetch(`https://api.notion.com/v1/${path}`, {
    ...init,
    headers: {
      authorization: `Bearer ${token}`,
      "notion-version": NOTION_VERSION,
      "content-type": "application/json",
      ...init.headers,
    },
  });
  if (!response.ok) throw new Error(`Notion request failed: ${response.status}`);
  return await response.json();
}

async function paginate(path: string, method: "GET" | "POST", body: Record<string, unknown> = {}): Promise<unknown[]> {
  const results: unknown[] = [];
  let cursor: string | undefined;
  do {
    const separator = path.includes("?") ? "&" : "?";
    const requestPath = method === "GET" && cursor
      ? `${path}${separator}start_cursor=${encodeURIComponent(cursor)}`
      : path;
    const payload = method === "POST" ? { ...body, ...(cursor ? { start_cursor: cursor } : {}) } : undefined;
    const page = await notionRequest(requestPath, {
      method,
      body: payload ? JSON.stringify(payload) : undefined,
    });
    if (!Array.isArray(page.results)) throw new Error("Notion pagination response lacks results");
    results.push(...page.results);
    cursor = page.has_more === true && typeof page.next_cursor === "string" ? page.next_cursor : undefined;
  } while (cursor);
  return results;
}

async function collectSnapshots(): Promise<Snapshot[]> {
  const snapshots: Snapshot[] = [];
  for (const dataSourceId of DATA_SOURCE_IDS) {
    const dataSource = await notionRequest(`data_sources/${dataSourceId}`);
    const databaseParent = dataSource.database_parent as Record<string, unknown> | undefined;
    if (databaseParent?.type !== "page_id" || databaseParent.page_id !== ROOT_DATABASE_ID) {
      throw new Error("Notion data source is no longer under the AI Security Database root");
    }
    const pages = await paginate(`data_sources/${dataSourceId}/query`, "POST", { page_size: 100 });
    for (const pageValue of pages) {
      const page = pageValue as Record<string, unknown>;
      const pageId = String(page.id ?? "");
      if (!/^[0-9a-f-]{36}$/i.test(pageId)) throw new Error("invalid Notion page id");
      const blocks = await paginate(`blocks/${pageId}/children?page_size=100`, "GET");
      snapshots.push({
        data_source_id: dataSourceId,
        page_id: pageId,
        observed_at: String(page.last_edited_time ?? page.created_time ?? new Date().toISOString()),
        payload: {
          schema_version: "notion-page-snapshot-v1",
          root_database_id: ROOT_DATABASE_ID,
          data_source_id: dataSourceId,
          page,
          blocks,
        },
      });
    }
  }
  return snapshots;
}

async function ingestSnapshot(snapshot: Snapshot, serviceKey: string): Promise<unknown> {
  if (!DATA_SOURCE_IDS.has(snapshot.data_source_id)) throw new Error("data source outside allowlist");
  if (!/^[0-9a-f-]{36}$/i.test(snapshot.page_id)) throw new Error("invalid page id");
  if (snapshot.payload.root_database_id !== ROOT_DATABASE_ID
    || snapshot.payload.data_source_id !== snapshot.data_source_id) {
    throw new Error("snapshot provenance does not match the AI Security Database root");
  }
  if (Number.isNaN(Date.parse(snapshot.observed_at))) throw new Error("invalid observed_at");
  const canonical = canonicalJson(snapshot.payload);
  const bytes = new TextEncoder().encode(canonical);
  const hash = await sha256Hex(bytes);
  const objectPath = `notion/${ROOT_DATABASE_ID}/${snapshot.page_id}/${hash}.json`;
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  if (!supabaseUrl) throw new Error("SUPABASE_URL is unavailable");

  const upload = await fetch(`${supabaseUrl}/storage/v1/object/knowledge-artifacts-private/${objectPath}`, {
    method: "POST",
    headers: {
      apikey: serviceKey,
      authorization: `Bearer ${serviceKey}`,
      "content-type": "application/json",
      "x-upsert": "false",
    },
    body: bytes,
  });
  if (!upload.ok && upload.status !== 409) {
    throw new Error(`Storage upload failed: ${upload.status}`);
  }

  const capturedAt = new Date().toISOString();
  const ingest = await fetch(`${supabaseUrl}/rest/v1/rpc/scaler_ingest_notion_page`, {
    method: "POST",
    headers: {
      apikey: serviceKey,
      authorization: `Bearer ${serviceKey}`,
      "content-type": "application/json",
    },
    body: JSON.stringify({
      p_data_source_id: snapshot.data_source_id,
      p_page_id: snapshot.page_id,
      p_content_hash: hash,
      p_byte_length: bytes.byteLength,
      p_storage_object_path: objectPath,
      p_observed_at: snapshot.observed_at,
      p_captured_at: capturedAt,
    }),
  });
  if (!ingest.ok) {
    const problem = await ingest.json().catch(() => ({ message: "ledger ingestion failed" }));
    throw new Error(typeof problem?.message === "string" ? problem.message : "ledger ingestion failed");
  }
  return await ingest.json();
}

Deno.serve(async (request: Request) => {
  if (request.method !== "POST") return new Response(null, { status: 405 });
  if (!serviceAuthorized(request)) return jsonResponse({ error: "service authentication required" }, 401);
  const serviceKey = request.headers.get("apikey") as string;

  try {
    const body = await request.json().catch(() => ({})) as Record<string, unknown>;
    const mode = body.mode === "ingest_payloads" ? "ingest_payloads" : "collect";
    const snapshots = mode === "collect"
      ? await collectSnapshots()
      : Array.isArray(body.snapshots) ? body.snapshots as Snapshot[] : [];
    if (snapshots.length === 0 || snapshots.length > 100) {
      return jsonResponse({ error: "one to one hundred snapshots required" }, 400);
    }
    const results: unknown[] = [];
    for (const snapshot of snapshots) results.push(await ingestSnapshot(snapshot, serviceKey));
    return jsonResponse({ mode, root_database_id: ROOT_DATABASE_ID, results });
  } catch (error) {
    return jsonResponse({ error: error instanceof Error ? error.message : "collector failed" }, 500);
  }
});
