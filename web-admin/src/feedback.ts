export type Question = { title: string; body: string; action: string; danger?: boolean };
export type Message = { text: string; bad?: boolean };

/** Questions and short messages for the user. <Feedback> shows them, and fills these in when it appears. */
export const feedback = {
  ask: (_question: Question): Promise<boolean> => Promise.resolve(false),
  tell: (_message: Message): void => {},
};
