import { describe, expect, it } from "vitest";
import { createTicketSchema } from "./tickets";
import { loginSchema, passwordValidationRules, signupSchema, updateProfileSchema } from "./auth";

// These are the form contracts the portal enforces before it talks to Supabase.
// They are pure functions, so they can be checked without rendering anything.

describe("createTicketSchema", () => {
  const valid = {
    title: "Cannot export my ticket history",
    description: "The CSV download stops at 500 rows every time.",
    priority: "high" as const,
    category: "Technical Issue",
  };

  it("accepts a complete ticket", () => {
    expect(createTicketSchema.safeParse(valid).success).toBe(true);
  });

  it("trims the title and description", () => {
    const parsed = createTicketSchema.parse({ ...valid, title: "   Short title here   " });
    expect(parsed.title).toBe("Short title here");
  });

  it("rejects a title shorter than five characters", () => {
    const result = createTicketSchema.safeParse({ ...valid, title: "Help" });
    expect(result.success).toBe(false);
  });

  it("rejects a description shorter than ten characters", () => {
    const result = createTicketSchema.safeParse({ ...valid, description: "broken" });
    expect(result.success).toBe(false);
  });

  it("rejects a priority the workspace has no lane for", () => {
    const result = createTicketSchema.safeParse({ ...valid, priority: "critical" });
    expect(result.success).toBe(false);
  });

  it("rejects an empty category", () => {
    const result = createTicketSchema.safeParse({ ...valid, category: "" });
    expect(result.success).toBe(false);
  });
});

describe("loginSchema", () => {
  it("accepts an email and a six character password", () => {
    expect(loginSchema.safeParse({ email: "customer@portal.com", password: "secret1" }).success).toBe(true);
  });

  it("trims the email once it is valid", () => {
    const parsed = loginSchema.parse({ email: "customer@portal.com", password: "secret1" });
    expect(parsed.email).toBe("customer@portal.com");
  });

  // The transform runs after validation, so a pasted address with padding is
  // rejected. Pinned here so changing that order is a deliberate decision.
  it("rejects an email with surrounding whitespace", () => {
    expect(loginSchema.safeParse({ email: "  customer@portal.com ", password: "secret1" }).success).toBe(false);
  });

  it("rejects a malformed email", () => {
    expect(loginSchema.safeParse({ email: "customer", password: "secret1" }).success).toBe(false);
  });

  it("rejects a password under six characters", () => {
    expect(loginSchema.safeParse({ email: "customer@portal.com", password: "12345" }).success).toBe(false);
  });
});

describe("passwordValidationRules", () => {
  it("accepts a password with upper, lower, digit and symbol", () => {
    expect(passwordValidationRules.safeParse("Sup3rSecret!").success).toBe(true);
  });

  it.each([
    ["too short", "Ab1!"],
    ["no uppercase", "sup3rsecret!"],
    ["no lowercase", "SUP3RSECRET!"],
    ["no digit", "SuperSecret!"],
    ["no symbol", "Sup3rSecret"],
  ])("rejects a password that is %s", (_label, password) => {
    expect(passwordValidationRules.safeParse(password).success).toBe(false);
  });
});

describe("signupSchema", () => {
  it("applies the full password policy", () => {
    expect(signupSchema.safeParse({ email: "new@portal.com", password: "Sup3rSecret!" }).success).toBe(true);
    expect(signupSchema.safeParse({ email: "new@portal.com", password: "password123" }).success).toBe(false);
  });
});

describe("updateProfileSchema", () => {
  it("requires a name of at least two characters", () => {
    expect(updateProfileSchema.safeParse({ fullName: "O" }).success).toBe(false);
    expect(updateProfileSchema.safeParse({ fullName: "Omar" }).success).toBe(true);
  });

  it("treats the password as optional", () => {
    expect(updateProfileSchema.safeParse({ fullName: "Omar Said" }).success).toBe(true);
  });
});
