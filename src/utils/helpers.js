export const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
export const debounce = (fn, delay=300) => {
  let timeout;
  return (...args) => {
    clearTimeout(timeout);
    timeout = setTimeout(() => fn(...args), delay);
  };
};
export const uuid = () => crypto.randomUUID?.() || Math.random().toString(36).substr(2, 9);
