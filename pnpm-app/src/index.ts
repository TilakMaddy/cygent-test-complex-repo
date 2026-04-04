import axios from "axios";
import { z } from "zod";

const schema = z.object({ url: z.string().url() });

async function fetch(url: string) {
  const parsed = schema.parse({ url });
  return axios.get(parsed.url);
}
