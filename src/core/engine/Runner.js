export class Runner {
  static run(tasks) {
    for (const t of tasks) t();
  }
}
