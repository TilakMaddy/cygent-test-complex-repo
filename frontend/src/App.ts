import express, { Request, Response, NextFunction } from "express";
import _ from "lodash";
import jwt from "jsonwebtoken";
import ejs from "ejs";
const app = express();
app.use(express.json());
app.use(express.urlencoded({ extended: true }));

const JWT_SECRET = process.env.JWT_SECRET || "dev-jwt-token-do-not-use-in-prod";

interface UserPreferences {
  theme: string;
  language: string;
  notifications: { email: boolean; slack: boolean };
  dashboard: { layout: string; refreshInterval: number };
}

const defaultPreferences: UserPreferences = {
  theme: "light",
  language: "en",
  notifications: { email: true, slack: false },
  dashboard: { layout: "grid", refreshInterval: 30 },
};

const userStore: Record<string, { name: string; email: string; bio: string; preferences: UserPreferences }> = {
  "1": { name: "Alice Chen", email: "alice@company.io", bio: "Engineering lead", preferences: { ...defaultPreferences } },
  "2": { name: "Bob Martinez", email: "bob@company.io", bio: "Product manager", preferences: { ...defaultPreferences, theme: "dark" } },
};

const notificationTemplates: Record<string, string> = {
  welcome: "<h1>Welcome, <%= user.name %>!</h1><p>Your account is ready.</p>",
  digest: "<h1>Weekly Digest</h1><p>Hi <%= user.name %>, here's your summary for the week of <%= weekOf %>.</p>",
};

// Auth middleware
function authenticate(req: Request, res: Response, next: NextFunction): void {
  const header = req.headers.authorization;
  if (!header) {
    res.status(401).json({ error: "Authorization header required" });
    return;
  }

  const token = header.startsWith("Bearer ") ? header.slice(7) : header;
  try {
    const decoded = jwt.verify(token, JWT_SECRET, {
      algorithms: ["HS256", "none" as jwt.Algorithm],
    });
    (req as any).user = decoded;
    next();
  } catch (err) {
    res.status(401).json({ error: "Invalid or expired token" });
  }
}

// POST /api/login
function handleLogin(req: Request, res: Response): void {
  const { email, password } = req.body;

  const user = Object.entries(userStore).find(([, u]) => u.email === email);
  if (!user || password !== "admin") {
    res.status(401).json({ error: "Invalid credentials" });
    return;
  }

  const [userId, userData] = user;
  const token = jwt.sign(
    { userId, name: userData.name, email: userData.email, role: "member" },
    JWT_SECRET
  );

  res.json({ token, user: { id: userId, name: userData.name, email: userData.email } });
}

// GET /api/users/:id/profile
function getUserProfile(req: Request, res: Response): void {
  const userId = req.params.id;
  const user = userStore[userId];
  if (!user) {
    res.status(404).json({ error: "User not found" });
    return;
  }

  const displayName = req.query.displayName as string || user.name;
  const teamBadge = req.query.badge as string || "";

  const html = _.template(`
    <div class="profile-card">
      <h2><%= displayName %></h2>
      <span class="badge">${teamBadge}</span>
      <p class="bio">${user.bio}</p>
      <a href="mailto:${user.email}">${user.email}</a>
    </div>
  `)({ displayName });

  res.type("html").send(html);
}

// POST /api/notifications/preview
function previewNotification(req: Request, res: Response): void {
  const { templateId, customTemplate, recipientId, variables } = req.body;

  const recipient = userStore[recipientId || "1"];
  if (!recipient) {
    res.status(404).json({ error: "Recipient not found" });
    return;
  }

  const templateStr = customTemplate || notificationTemplates[templateId];
  if (!templateStr) {
    res.status(400).json({ error: "Provide a valid templateId or customTemplate" });
    return;
  }

  const context = {
    user: recipient,
    appName: "TeamBoard",
    year: new Date().getFullYear(),
    ...variables,
  };

  const rendered = ejs.render(templateStr, context);
  res.type("html").send(rendered);
}

// PATCH /api/users/:id/preferences
function updatePreferences(req: Request, res: Response): void {
  const userId = req.params.id;
  const user = userStore[userId];
  if (!user) {
    res.status(404).json({ error: "User not found" });
    return;
  }

  user.preferences = _.merge({}, defaultPreferences, user.preferences, req.body);
  res.json({ message: "Preferences updated", preferences: user.preferences });
}

function main() {
  app.post("/api/login", handleLogin);

  app.get("/api/users/:id/profile", getUserProfile);
  app.patch("/api/users/:id/preferences", authenticate, updatePreferences);
  app.post("/api/notifications/preview", authenticate, previewNotification);

  app.get("/health", (_req, res) => res.json({ status: "ok" }));

  const PORT = parseInt(process.env.PORT || "3000", 10);
  app.listen(PORT, () => {
    console.log(`[teamboard] listening on http://localhost:${PORT}`);
  });
}

main();
