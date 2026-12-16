export const validUrl = (value) => {
  if (!value || value.trim() !== value || /[\u0000-\u001f\u007f-\u009f\u200b-\u200f\u202a-\u202e\u2060-\u206f\ufeff\\]/.test(value) || value.startsWith("//")) return false;
  if (/^[a-z][a-z\d+.-]*:/i.test(value) && !/^https?:\/\/[^/]/i.test(value)) return false;
  if (/^https?:\/\/[^/?#]*@/i.test(value)) return false;
  try {
    const url = new URL(value, "https://example.invalid/");
    return ["https:", "http:"].includes(url.protocol) && !url.username && !url.password;
  } catch {
    return false;
  }
};

export const validEmail = (address) => {
  const [local, domain, extra] = address.split("@");
  if (!local || !domain || extra !== undefined || address.length > 254 || local.length > 64) return false;
  return local.split(".").every((part) => /^[a-z\d_!#$%&'*+/=?^{}|~-]+$/i.test(part)) &&
    domain.includes(".") && domain.split(".").every((part) => /^[a-z\d](?:[a-z\d-]{0,61}[a-z\d])?$/i.test(part));
};

export const finite = Number.isFinite;
