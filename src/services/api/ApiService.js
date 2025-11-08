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
