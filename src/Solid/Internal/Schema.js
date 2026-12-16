export const normalizeZero = (n) => (n === 0 ? 0 : n);

export const lookupOwnImpl = (nothing, just, key, obj) =>
  Object.prototype.hasOwnProperty.call(obj, key) ? just(obj[key]) : nothing;

export const encodeFieldsImpl = (fields, record) => {
  const out = {};
  for (let i = 0; i < fields.length; i += 1) {
    const field = fields[i];
    out[field.name] = field.encode(record[field.name]);
  }
  return out;
};

export const decodeFieldsImpl = (either, left, right, atField, missing, fields, obj) => {
  const out = {};
  for (let i = 0; i < fields.length; i += 1) {
    const field = fields[i];
    if (!Object.prototype.hasOwnProperty.call(obj, field.name)) {
      return left(atField(field.name)(missing));
    }
    let failed = null;
    either((err) => { failed = err; })((val) => { out[field.name] = val; })(field.decode(obj[field.name]));
    if (failed !== null) return left(atField(field.name)(failed));
  }
  return right(out);
};

export const decodeArrayImpl = (either, left, right, atIndex, decodeItem, values) => {
  const out = new Array(values.length);
  for (let i = 0; i < values.length; i += 1) {
    let failed = null;
    either((err) => { failed = err; })((val) => { out[i] = val; })(decodeItem(values[i]));
    if (failed !== null) return left(atIndex(i)(failed));
  }
  return right(out);
};

export const encodeObjectImpl = (encodeItem, obj) => {
  const out = {};
  for (const key of Object.keys(obj)) {
    Object.defineProperty(out, key, {
      value: encodeItem(obj[key]),
      enumerable: true,
      writable: true,
      configurable: true,
    });
  }
  return out;
};

export const decodeObjectImpl = (either, left, right, atField, protoError, decodeItem, obj) => {
  const out = {};
  for (const key of Object.keys(obj)) {
    if (key === "__proto__") return left(atField(key)(protoError));
    let failed = null;
    either((err) => { failed = err; })((val) => {
      Object.defineProperty(out, key, {
        value: val,
        enumerable: true,
        writable: true,
        configurable: true,
      });
    })(decodeItem(obj[key]));
    if (failed !== null) return left(atField(key)(failed));
  }
  return right(out);
};
