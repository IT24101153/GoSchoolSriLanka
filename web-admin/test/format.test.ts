import assert from "node:assert/strict";
import test from "node:test";
import { whatsAppLink } from "../src/format.ts";

test("a WhatsApp link opens a chat with the message ready to send", () => {
  assert.equal(whatsAppLink("94771234567", "Hi Kamal & co"), "https://wa.me/94771234567?text=Hi%20Kamal%20%26%20co");
});

test("a WhatsApp link without a message just opens the chat", () => {
  assert.equal(whatsAppLink("94771234567"), "https://wa.me/94771234567");
});
