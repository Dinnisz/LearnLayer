// A written answer's item (a question about the exercise, a selected passage), laid out by `AnswerLayout`: sentences
// with their maths typeset in place, a formula on its own line set apart and centred, lists as lists.

import { memo, useMemo } from "react";
import { AnswerLayout } from "@core/problems/answerLayout";
import { MathView, NoteText } from "./Math";

export const AnswerText = memo(function AnswerText({ text, className }: { text: string; className?: string }) {
  const blocks = useMemo(() => AnswerLayout.blocks(text), [text]);
  return (
    <div className={`answer-text${className ? ` ${className}` : ""}`}>
      {blocks.map((block, index) => {
        if (block.kind === "formula")
          return <MathView key={index} latex={block.latex} display className="answer-text-formula" />;
        if (block.kind === "list") {
          const List = block.ordered ? "ol" : "ul";
          return (
            <List key={index} className="answer-text-list">
              {block.items.map((item, at) => (
                <li key={at}>
                  <NoteText text={item} />
                </li>
              ))}
            </List>
          );
        }
        return (
          <p key={index} className="answer-text-line">
            <NoteText text={block.text} />
          </p>
        );
      })}
    </div>
  );
});
