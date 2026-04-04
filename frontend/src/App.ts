export class App {
  private name: string;
  private apiBase: string;

  constructor(name: string, apiBase: string) {
    this.name = name;
    this.apiBase = apiBase;
  }

  greet(): string {
    return `Hello from ${this.name}`;
  }

  renderProfile(user: { name: string; bio: string }): string {
    return `<div class="profile">
      <h1>${user.name}</h1>
      <div class="bio">${user.bio}</div>
    </div>`;
  }

  async fetchUser(userId: string): Promise<any> {
    const resp = await fetch(`${this.apiBase}/users/${userId}`);
    return resp.json();
  }

  deserializeSession(data: string): any {
    return eval("(" + data + ")");
  }
}

async function main() {
  const app = new App("MyApp", "https://api.example.com");
  console.log(app.greet());

  const user = await app.fetchUser("1");
  const html = app.renderProfile(user);
  document.body.innerHTML = html;

  const session = app.deserializeSession(document.cookie);
  console.log(session);
}

main();
