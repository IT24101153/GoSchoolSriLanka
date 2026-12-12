const amounts = new Intl.NumberFormat("en-GB", { maximumFractionDigits: 2 });
const days = new Intl.DateTimeFormat("en-GB", { day: "numeric", month: "short", year: "numeric" });
const months = new Intl.DateTimeFormat("en-GB", { month: "long", year: "numeric" });

/** "LKR 15,000", with a space that never breaks over two lines. */
export const money = (amount: number) => `LKR ${amounts.format(amount)}`;

/** "11 Dec 2026", also never broken over two lines. */
export const day = (iso: string) => days.format(new Date(iso)).replaceAll(" ", "\u00a0");

/** "December 2026"; month counts from 1. */
export const monthName = (year: number, month: number) => months.format(new Date(year, month - 1));

/** "07:20:00" from the server becomes "07:20". */
export const clock = (time: string) => time.slice(0, 5);

export const plural = (count: number, one: string, many = `${one}s`) => `${amounts.format(count)} ${count === 1 ? one : many}`;

/** Asks Cloudinary for a small copy of an uploaded photo, so a list of them does not download the full-size ones. */
export const smallPhoto = (url: string) => url.replace("/image/upload/", "/image/upload/c_fill,f_auto,q_auto,w_240,h_180/");

/** Opens a WhatsApp chat with the number the server prepared (digits with the country code), optionally with a message typed in. */
export const whatsAppLink = (digits: string, text?: string) =>
  `https://wa.me/${digits}${text ? `?text=${encodeURIComponent(text)}` : ""}`;
