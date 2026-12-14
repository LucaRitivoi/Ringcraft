# Ringcraft — story mode outline

Status: **built in v1.05.** Story mode has a main menu button, its own save (`ringcraft.story`), and four difficulties picked at the create screen.

Agreed:
- Premise: **The Comeback**, told from the very first fight.
- The player starts at 0-0. The whole career happens inside the story. We do not pick up mid-career.
- About 10 fights.
- Fighting is **half** of the play time. The other half is story.
- A loss is part of the story, not a game over. The big one is Bendor, mid-story.
- The last fight is **Daniel Bendor**, the unbeaten heavyweight champion (67-0).

---

## 1. The story in one paragraph

You are 21, 0-0, heavyweight, and nobody knows your name. Ten fights later you are 9-0 and the champion Daniel Bendor picks you for an easy title defence on six weeks notice. He knocks you out in the first round. Four years pass. You are 25, cleared to fight, unranked and broke, with one coach who stayed. Ten fights stand between you and the man who ended you. He has still never lost.

The point of starting at 0-0: the player builds the record that gets taken away. The Bendor knockout hurts because the player earned everything before it.

---

## 2. The time budget (the 50/50 rule)

Fighting is half the play time. Story is the other half. Measured in real minutes.

| Part | Count | Time |
|---|---|---|
| Fights (3 rounds, most end early) | 8 | about 28 min |
| Bendor fights (both of them) | 2 | about 10 min |
| All fights together | 10 | about 38 min |
| Scenes, choices, camp, results | 12 chapters | about 38 min |

Rule for the writer: **each chapter has about as much reading and choosing as fighting.**
A five-round fight gets a longer scene. The two chapters with no fight carry about six minutes of story each.

---

## 3. Shape: 12 chapters, 10 fights

A fight chapter is: **scene, choice, camp, fight, result scene.**
A story chapter is: **two or three scenes, one choice, no fight.**

### Part one — the rise (chapters 1 to 6)

| Ch | Where | Story beat | Fight |
|---|---|---|---|
| 1 | Small hall, 300 people | Debut. Your coach paid for the medicals. You are nervous and it shows. | #1 Local journeyman, 8-9. You should win. |
| 2 | The Proving Ground | A Ringcraft FC contract if you finish him in round one. | #2 Hungry prospect, 6-0. Win, or back to small halls. |
| 3 | Iron Circuit, main event | First real money. A rival your age keeps calling you out. | #3 The rival, first meeting. You win a close one. |
| 4 | Iron Circuit | You are 3-0 and moving fast. First ranked opponent. | #4 Ranked veteran, changes levels, tries to wrestle you. |
| 5 | Ringcraft FC, co-main | You are 4-0 and the phone rings: Bendor needs an opponent for a title defence. Your coach says it is too soon. | #5 Title eliminator, must-win, 5 rounds. Win and you get the shot. |
| 6 | Title fight | Bendor is calm. He does not know your name. | #6 **Bendor, title fight. You lose. Round one. Written in, you cannot win it.** |

### Part two — the four years (chapters 7 and 8)

| Ch | Where | Story beat | Fight |
|---|---|---|---|
| 7 | Hospital, gym, kitchen table | The knockout, the medical suspension, the money running out, the coach who stays. | No fight. All story. |
| 8 | Small hall again | You are 25 and unranked. The comeback, in front of 500 people who came to see if you still can. | #7 Careful veteran, 20-12. A safe, slow fight to test your chin. |

### Part three — the climb back (chapters 9 to 12)

| Ch | Where | Story beat | Fight |
|---|---|---|---|
| 9 | Ringcraft FC, main card | The rival is now #1 contender and has talked about you for four years. | #8 The rival, second meeting, 5 rounds. You must win. |
| 10 | Co-main event | The promoter offers a shortcut: take the next fight hurt, on short notice, and the title shot is yours. | #9 Former champion, must-win, 5 rounds. |
| 11 | The gym, the office | The contract for the title fight. The camp. One hard choice about your coach or your health. | No fight. All story. |
| 12 | Title fight, 5 rounds | Bendor, 67-0, every attribute. He knows your name now. | #10 **Bendor, the ending.** |

Notes:
- Chapter 6 is the scripted loss. You cannot win it. That is the story.
- Chapters 4, 8 and 9 can be lost, and the story carries on. A loss costs fans, money and a ranking place, and changes the next scene.
- Chapter 5 is must-win: lose it and you get one more chance at it two chapters later, with a worse contract.
- Chapter 10 is must-win. Lose it and the promoter drops you, and the story goes to a short "not this time" ending.
- In chapter 7 the player can choose to walk away. That gives a short alternate ending, not a dead end.

---

## 4. What the player feels at each stage

| Stage | What the player should feel |
|---|---|
| Chapters 1–2 | Nerves. Small numbers. Purse under 5,000 dollars. |
| Chapters 3–5 | Momentum. Ranked names start to matter. The coach warns you. |
| Chapter 6 | Shock. One minute of fight, then a cut scene. The save shows the loss. |
| Chapters 7–8 | Quiet. No crowd noise. The first fight back is slow and careful. |
| Chapters 9–11 | Urgency. The body is older. Every fight is about the shot. |
| Chapter 12 | The full 5 rounds, with a longer scene before it. |

---

## 5. Cast

1. **You.** Heavyweight only, because the final boss is the heavyweight champion. Name, nickname, style and look from a short create screen. Start at 0-0, age 21.
2. **The coach.** Old, honest, one bad knee. Paid for your medicals. Warned you about Bendor.
3. **The rival.** Same age, same division. You beat him in chapter 3, he talks for four years, you meet again in chapter 9.
4. **The promoter.** Friendly on camera, cold in the office. Offers the shortcut in chapter 10.
5. **Daniel Bendor.** The champion. Calm, does not trash talk. Two fights: chapter 6 (he wins in a minute) and chapter 12 (the ending).

---

## 6. Choices

Three kinds only.

- **Talk choice.** Two or three replies. Moves a flag, fans or morale. No fight.
- **Camp choice.** What you train for the next fight. Reuses the career camps and their trade-offs.
- **Story fork.** A real branch that rejoins two chapters later.

Rules:
- Every choice changes something you can see: purse, fans, a cut, a camp bonus, a commentary line, or who stands across the cage.
- No choice makes the story unwinnable. Bad choices cost money, fans or health, not the run.
- One flag store: `STORY.flags`. Plain values only.

---

## 7. What the game already has (reuse)

| Need | Already in the game |
|---|---|
| A fight with a set opponent | `carMatch()` pattern and `showTape()` |
| Result hooks and a result line | `carResult()` pattern, `game.note` |
| Camps and their trade-offs | `CAMPS`, `CAMPK` |
| Choice screens | `EVENTS` and `carEventPick()` as the template |
| Talk scenes | The `.quote` panel and the card overlay |
| News beats | `carNews()` |
| End screen, legends | `showVictory()`, `retireToHOF()`, `HOF` |
| Bendor and the roster names | `rosterSpec('bendor')` |
| Commentary reactions | `comm` events, `say()` |

The work is story, scenes and glue, not a new fight game.

---

## 8. What must be built (later)

1. One data block in `index.html`: `const STORY = { chapters: [...] }`. Text, choices, flags, fight specs. No logic.
2. A scene screen: wide shot, 2 to 4 lines, 2 or 3 buttons. Reuses the overlay card.
3. A chapter runner: reads the chapter list, applies flags, hands the fight to the tape screen, reads the result.
4. Hand-written opponents: a `storySpec(id)` builder, like `cSpec()` but from the story block. The ten men are written by hand, with fixed records and styles.
5. A separate save: key `ringcraft.story`, with a version field. It never touches career or gym saves.
6. A story end screen: epilogue that changes with two or three flags, then an option to keep the run in the hall of fame.
7. A main menu button, with a line that says story is a separate save.

Rough size: 400 to 700 lines, most of it words.

---

## 9. Save shape (draft)

```
ringcraft.story = {
  v: 1,
  chap: 6,            // current chapter
  flags: {},          // {rival1:'split', bendorKo:1, coachStayed:1, shortcut:0}
  you: {...},         // same shape as the career fighter, starts at age 21, 0-0
  rec: [5, 0],
  purse, fans, wear,  // purse and fans both reset after the four years
  hist: []            // every fight so far, including the loss
}
```

---

## 10. Tone (decided)

Realistic, heavy on drama, happy ending. In the spirit of Southpaw: the drama is in the rooms, not in the cage. Death and injury happen off screen and are told in text.

The full chapter script is in `story-mode-script.md`: the lines, the eight choices, the ten opponents and both Bendor fights. Nothing is in the game yet.

## v1.07 — the scenes are animated

Each chapter now opens as a short scene, not a card of text.

- Two people stand in a room that fits the chapter: hall, gym, office, bedroom.
- They are drawn with the game person sprite: coach, mother, sister, Black, Ward, Bendor.
- The shot creeps in slowly. It fades from black and back to black.
- One line at a time at the bottom, typed out, with the speaker name.
- Tap, space or enter shows the whole line, then the next line. It also plays on its own.
- When the scene ends, the choice card opens without the same lines again.
- A scene plays one time only. The story save remembers it.

Still text only: the after-fight card, the two endings, the walk-away text.
- The people in the scenes have voice: a small synthesized talk sound, one blip per syllable, pitched per speaker.

## v1.09 — story text is a scene, and the story result is true

- Every text beat now plays as a scene: chapter open, after the fight, both endings.
- The after scene starts with the real result of the fight (win or loss, method, round).
- Story text uses {REC} (the record) so lines do not lie about it.
- The Ward chapter no longer says split decision when you knocked him out.
