import { useEffect, useRef, useState } from "react";
import { feedback, type Message, type Question } from "../feedback";
import { Icon } from "./Icon";

/** The one place that asks "are you sure?" and says how something went. Rendered once, next to the pages. */
export function Feedback() {
  const [question, setQuestion] = useState<(Question & { answer: (yes: boolean) => void }) | null>(null);
  const [message, setMessage] = useState<Message | null>(null);
  const dialog = useRef<HTMLDialogElement>(null);
  const toast = useRef<HTMLDivElement>(null);

  useEffect(() => {
    feedback.ask = (asked) => new Promise((answer) => setQuestion({ ...asked, answer }));
    feedback.tell = setMessage;
  }, []);

  useEffect(() => {
    if (question) dialog.current!.showModal();
  }, [question]);

  useEffect(() => {
    const box = toast.current!;
    if (!message) return;
    if (!box.matches(":popover-open")) box.showPopover();
    if (message.bad) return; // a problem stays until it is closed
    let timer = setTimeout(hide, 5000);
    function hide() {
      if (box.matches(":hover, :focus-within")) timer = setTimeout(hide, 2000);
      else box.hidePopover();
    }
    return () => clearTimeout(timer);
  }, [message]);

  function answered() {
    question?.answer(dialog.current!.returnValue === "yes");
    dialog.current!.returnValue = ""; // or pressing Esc next time would repeat this answer
    setQuestion(null);
  }

  return (
    <>
      <dialog ref={dialog} className="modal" aria-labelledby="question" aria-describedby="question-more" closedby="any" onClose={answered}>
        {question && (
          <form method="dialog">
            <h1 id="question">{question.title}</h1>
            <p id="question-more" className="muted">
              {question.body}
            </p>
            <div className="buttons">
              {/* First, so it has the focus: pressing Enter by accident changes nothing. */}
              <button className="button quiet" value="">
                Cancel
              </button>
              <button className={question.danger ? "button danger" : "button"} value="yes">
                {question.action}
              </button>
            </div>
          </form>
        )}
      </dialog>

      <section aria-label="Notifications">
        <p className="sr-only" role="status">
          {message?.text}
        </p>
        <div ref={toast} id="toast" className={message?.bad ? "toast bad" : "toast"} popover="manual">
          <Icon name={message?.bad ? "alert" : "done"} />
          <span>{message?.text}</span>
          <button type="button" aria-label="Close" popoverTarget="toast" popoverTargetAction="hide">
            <Icon name="close" />
          </button>
        </div>
      </section>
    </>
  );
}
