export const innerHTML = (element) => () => element.innerHTML;

export const inputEvent = () => new Event("input", { bubbles: true });
