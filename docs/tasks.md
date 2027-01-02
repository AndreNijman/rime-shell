# Tasks from another program

The Tasks page keeps its list in `~/.config/rime-shell/src/user_data/tasks.json`.
If your tasks live somewhere else, such as an issue tracker or a to-do service,
the page can show and change those instead.

Put an executable file at `~/.config/rime-shell/task-source`. The shell looks for
it when the page is first shown, and each time it is opened while there is none.
Without one, nothing changes. While there is one, `tasks.json` is neither read nor
written.

The shell runs it as you, with no shell in between, and reads one JSON object from
its output. It should answer within a second or so; after a minute it is stopped.

## `task-source list`

Asked when the page opens, every 15 seconds while it stays open, and after each
change.

```json
{
  "groups": [{ "id": "home", "name": "Home" }],
  "urgencies": ["low", "medium", "high", "urgent"],
  "url": "https://example.org/tasks",
  "say": "Add a comment",
  "remove": "Cancel task",
  "message": "1 needs an answer",
  "tasks": [
    {
      "id": "HOME-12",
      "title": "Water the plants",
      "column": 0,
      "group": "home",
      "tag": "HOME-12",
      "urgency": "high",
      "dueDate": "2030-01-31 18:00",
      "note": "Which ones?",
      "tone": "warning",
      "say": "Answer",
      "locked": "",
      "url": "https://example.org/tasks/12"
    }
  ]
}
```

A task needs `id`, `title` and `column` (0 To Do, 1 Ongoing, 2 Done). The rest can
be left out:

| Field | What it does |
| --- | --- |
| `groups`, `group` | Chips above the board that show one group. A new task goes to the group shown, or to the one picked while typing it (Tab goes through them). |
| `urgencies` | Which of `low`, `medium`, `high` and `urgent` can be picked. |
| `dueDate` | `YYYY-MM-DD`, or `YYYY-MM-DD HH:MM`. |
| `tag` | A short name above the title. |
| `note` | A line under the title. With `"tone": "warning"` it stands out. |
| `locked` | Why this task can't be changed here. It can still be opened. |
| `say` | The hint of a field for a word about the task. On the list it is for every task, on a task only for that one. |
| `remove` | What ✕ does, if that isn't deleting. |
| `url` | An `http` or `https` address, opened with ↗. |
| `message` | Shown above the board. |

## `task-source show ID`

Asked when a card is opened. Answers `{ "text": "…" }`, shown on the card as plain
text.

## `task-source do`

Gets one line of JSON on its standard input:

```json
{ "do": "add", "title": "Buy milk", "column": 0, "group": "home" }
{ "do": "set", "id": "HOME-12", "key": "title", "value": "Water all plants" }
{ "do": "set", "id": "HOME-12", "key": "urgency", "value": "" }
{ "do": "set", "id": "HOME-12", "key": "dueDate", "value": "2030-01-31" }
{ "do": "move", "id": "HOME-12", "column": 1 }
{ "do": "say", "id": "HOME-12", "text": "Only the big ones" }
{ "do": "remove", "id": "HOME-12" }
```

An empty `value` clears the urgency or the date. Changes come one at a time, in the
order they were made. Answer `{}`, or `{ "message": "…" }` to say something about it.

## When something goes wrong

Any answer can be `{ "error": "…" }`. The page shows the text, and after a failed
change it goes back to what `list` says.

`tests/lib/fake-task-source` is a small complete example.
