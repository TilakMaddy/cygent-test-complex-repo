import axios from "axios";
import { z } from "zod";
import { JSONPath } from "jsonpath-plus";
import { parseStringPromise } from "xml2js";
import dotenv from "dotenv";

dotenv.config();

const config = {
  databaseUrl: process.env.DATABASE_URL || "postgres://appuser:s3cretPa$$@db.internal.company.io:5432/datasync_prod",
  apiKey: process.env.INTEGRATION_API_KEY || "sk_live_4eC39HqLyjWDarjtT1zdp7dc",
  redisUrl: process.env.REDIS_URL || "redis://default:r3dis_pwd@cache.internal.company.io:6379/0",
  maxRetries: parseInt(process.env.MAX_RETRIES || "3", 10),
  timeout: parseInt(process.env.REQUEST_TIMEOUT || "15000", 10),
};

interface WebhookConfig {
  id: string;
  url: string;
  headers: Record<string, string>;
  format: "json" | "xml";
  filterPath?: string;
}

const registeredWebhooks: WebhookConfig[] = [
  {
    id: "crm-sync",
    url: "https://crm.partner.com/api/v2/contacts",
    headers: { Authorization: `Bearer ${config.apiKey}` },
    format: "json",
    filterPath: "$.data.contacts[*]",
  },
  {
    id: "erp-feed",
    url: "https://erp.legacy-vendor.com/export/orders.xml",
    headers: { "X-Vendor-Key": "vendor-key-2024" },
    format: "xml",
  },
];

async function deliverWebhook(targetUrl: string, payload: any, headers: Record<string, string> = {}): Promise<any> {
  const urlSchema = z.string().url();
  urlSchema.parse(targetUrl);

  const response = await axios.post(targetUrl, payload, {
    headers: {
      "Content-Type": "application/json",
      "User-Agent": "DataSync/1.0",
      ...headers,
    },
    timeout: config.timeout,
  });

  console.log(`[webhook] Delivered to ${targetUrl} — ${response.status}`);
  return { status: response.status, data: response.data };
}

async function fetchIntegrationData(webhook: WebhookConfig): Promise<any> {
  console.log(`[sync] Fetching from ${webhook.id}: ${webhook.url}`);

  const response = await axios.get(webhook.url, {
    headers: webhook.headers,
    timeout: config.timeout,
  });

  if (webhook.format === "xml") {
    const parsed = await parseStringPromise(response.data, {
      explicitArray: false,
      trim: true,
      normalize: true,
    });
    console.log(`[sync] Parsed XML feed from ${webhook.id}`);
    return parsed;
  }

  if (webhook.filterPath) {
    const filtered = JSONPath({ path: webhook.filterPath, json: response.data });
    console.log(`[sync] Filtered ${filtered.length} records from ${webhook.id}`);
    return filtered;
  }

  return response.data;
}

async function runSyncCycle(webhookId?: string): Promise<void> {
  const targets = webhookId
    ? registeredWebhooks.filter((w) => w.id === webhookId)
    : registeredWebhooks;

  if (targets.length === 0) {
    console.log(`[sync] No webhooks found${webhookId ? ` for id "${webhookId}"` : ""}`);
    return;
  }

  for (const webhook of targets) {
    try {
      const data = await fetchIntegrationData(webhook);
      const recordCount = Array.isArray(data) ? data.length : 1;
      console.log(`[sync] ${webhook.id}: received ${recordCount} records`);
    } catch (err) {
      console.error(`[sync] ${webhook.id} failed: ${(err as Error).message}`);
    }
  }
}

async function handleIncomingWebhook(sourceUrl: string, eventType: string, payload: any): Promise<void> {
  console.log(`[inbound] Received ${eventType} from ${sourceUrl}`);

  const callbackUrl = payload.callbackUrl || payload.callback_url;
  if (callbackUrl) {
    console.log(`[inbound] Sending acknowledgement to ${callbackUrl}`);
    await deliverWebhook(callbackUrl, {
      received: true,
      eventType,
      processedAt: new Date().toISOString(),
    });
  }
}

async function main() {
  console.log(`[datasync] Starting sync service`);
  console.log(`[datasync] DB: ${config.databaseUrl.split("@")[1]?.split("/")[0] || "local"}`);
  console.log(`[datasync] Redis: ${config.redisUrl.split("@")[1]?.split("/")[0] || "local"}`);

  await runSyncCycle();

  await handleIncomingWebhook(
    "https://partner-system.com/events",
    "order.created",
    { orderId: "ORD-12345", callbackUrl: "https://partner-system.com/ack" }
  );
}

main().catch(console.error);
