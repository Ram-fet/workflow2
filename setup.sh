#!/usr/bin/env bash
set -e
set -u

PROJECT_NAME=${1:-"frontend-app"}

# ---------------------------------------------------------
# 🧠 Detect Framework
# ---------------------------------------------------------
detect_framework() {
  if [ -f "package.json" ]; then
    if grep -q '"react"' package.json; then echo "react"
    elif grep -q '"vue"' package.json; then echo "vue"
    elif grep -q '"svelte"' package.json; then echo "svelte"
    elif grep -q '"solid-js"' package.json; then echo "solid"
    else echo "universal"; fi
  else
    echo "universal"
  fi
}
FRAMEWORK=$(detect_framework)
echo "📦 Detected framework: $FRAMEWORK"

# ---------------------------------------------------------
# 🧱 Create Folder Structure
# ---------------------------------------------------------
mkdir -p src/{app,core/{hooks,engine,context},components/{layout,ui,features},services/{api,db,integrations},utils,styles,tests}

# ---------------------------------------------------------
# 🧩 Utilities & Patterns
# ---------------------------------------------------------
cat <<'EOF' > src/utils/helpers.js
export const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
export const debounce = (fn, delay=300) => {
  let timeout;
  return (...args) => {
    clearTimeout(timeout);
    timeout = setTimeout(() => fn(...args), delay);
  };
};
export const uuid = () => crypto.randomUUID?.() || Math.random().toString(36).substr(2, 9);
EOF

mkdir -p src/core/engine src/services/api

cat <<'EOF' > src/core/engine/Factory.js
import { ApiService } from "../../services/api/ApiService.js";
export class Factory {
  static create(type, config) {
    switch (type) {
      case "api":
        return new ApiService(config);
      default:
        throw new Error(`Unknown type: ${type}`);
    }
  }
}
EOF

cat <<'EOF' > src/services/api/ApiService.js
export class ApiService {
  constructor(config = {}) {
    this.baseURL = config.baseURL || "https://api.example.com";
  }
  async get(endpoint) {
    const res = await fetch(`${this.baseURL}${endpoint}`);
    if (!res.ok) throw new Error(`API Error: ${res.status}`);
    return res.json();
  }
}
EOF

cat <<'EOF' > src/core/engine/CommandManager.js
export class CommandManager {
  constructor() { this.history = []; }
  execute(command) {
    command.execute();
    this.history.push(command);
  }
  undo() {
    const command = this.history.pop();
    if (command?.undo) command.undo();
  }
}
EOF

cat <<'EOF' > src/core/engine/Runner.js
export class Runner {
  static run(tasks) {
    for (const t of tasks) t();
  }
}
EOF

# ---------------------------------------------------------
# 🐳 Docker + Nginx
# ---------------------------------------------------------
cat <<'EOF' > Dockerfile
FROM node:20-alpine AS build
WORKDIR /app
COPY package*.json ./
RUN npm install
COPY . .
RUN npm run build

FROM nginx:alpine
COPY --from=build /app/dist /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf
EXPOSE 80
CMD ["nginx", "-g", "daemon off;"]
EOF

cat <<'EOF' > nginx.conf
server {
  listen 80;
  server_name _;
  root /usr/share/nginx/html;
  index index.html;
  location / {
    try_files $uri /index.html;
  }
}
EOF

cat <<'EOF' > .dockerignore
node_modules
dist
.git
Dockerfile
EOF

# ---------------------------------------------------------
# 🧼 ESLint + Prettier
# ---------------------------------------------------------
cat <<'EOF' > .eslintrc.json
{
  "env": { "browser": true, "es2021": true },
  "extends": ["eslint:recommended", "plugin:react/recommended", "prettier"],
  "parserOptions": { "ecmaVersion": "latest", "sourceType": "module" },
  "rules": { "no-unused-vars": "warn", "react/prop-types": "off" }
}
EOF

cat <<'EOF' > .prettierrc
{
  "semi": true,
  "singleQuote": true,
  "printWidth": 100,
  "trailingComma": "es5"
}
EOF

# ---------------------------------------------------------
# 🧩 AUTOMATIC GITHUB REPO CREATION
# ---------------------------------------------------------
echo ""
read -p "🧾 Create and push GitHub repository automatically? (y/n): " setup_git
if [[ $setup_git == "y" ]]; then
  read -p "Enter your GitHub username: " github_user
  read -p "Enter repository name: " github_repo

  echo "⚙️  Creating GitHub repo..."
  git init
  git add .
  git commit -m "Initial setup with architecture and configs"

  gh repo create "$github_user/$github_repo" --public --source=. --remote=origin --push || {
    echo "⚠️ GitHub repo creation failed. Please check your authentication."
  }
  echo "✅ Repository created: https://github.com/$github_user/$github_repo"
fi

# ---------------------------------------------------------
# ☁️ AUTO RENDER SERVICE CREATION
# ---------------------------------------------------------
read -p "☁️  Auto-create Render deploy service? (y/n): " setup_render
if [[ $setup_render == "y" ]]; then
  if [ -z "${RENDER_API_KEY:-}" ]; then
    echo "❌ RENDER_API_KEY not set. Export it first!"
    echo "Run: echo 'export RENDER_API_KEY=your_key_here' >> ~/.bashrc && source ~/.bashrc"
    exit 1
  fi

  echo "🌍 Creating Render web service for $PROJECT_NAME..."
  payload=$(cat <<EOF
{
  "serviceDetails": {
    "name": "$PROJECT_NAME",
    "type": "web_service",
    "env": "static",
    "repo": "https://github.com/$github_user/$github_repo",
    "branch": "main",
    "buildCommand": "npm install && npm run build",
    "publishPath": "dist"
  }
}
EOF
)
  response=$(curl -s -X POST "https://api.render.com/v1/services" \
    -H "Authorization: Bearer $RENDER_API_KEY" \
    -H "Content-Type: application/json" \
    -d "$payload")

  echo "Render response: $response"
  hook=$(echo "$response" | grep -o '"deployId":"[^"]*"' | head -1 | cut -d':' -f2 | tr -d '"')

  if [[ -n "$hook" ]]; then
    mkdir -p .github/workflows
    cat <<EOF > .github/workflows/ci.yml
name: CI/CD + Render Auto Deploy
on:
  push:
    branches: [main]
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout
        uses: actions/checkout@v4
      - name: Setup Node
        uses: actions/setup-node@v4
        with:
          node-version: 20
      - name: Install + Build
        run: npm ci && npm run build
  deploy:
    needs: build
    runs-on: ubuntu-latest
    steps:
      - name: Trigger Render Deploy
        run: curl -X POST https://api.render.com/deploy/$hook
EOF
    echo "✅ CI/CD with Render auto-deploy configured."
  else
    echo "⚠️ Could not fetch deploy hook. Check Render API response."
  fi
fi

# ---------------------------------------------------------
# ✅ Summary
# ---------------------------------------------------------
echo ""
echo "=============================================="
echo "✅ Project setup complete for: $PROJECT_NAME"
echo "📦 Framework: $FRAMEWORK"
echo "🐳 Docker + ESLint + Prettier ready"
echo "🧾 GitHub & Render automation configured"
echo "=============================================="
