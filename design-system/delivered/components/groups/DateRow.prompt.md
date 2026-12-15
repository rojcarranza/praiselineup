Date row for Lineup and Schedule lists.
```jsx
<ListGroup>
  <DateRow weekday="Sun" day="8" title="This Sunday" kind="Service" subtitle="Riverside Church · drums · 3 of 5 ready" group="church" />
  <DateRow weekday="Tue" day="10" title="Rehearsal" kind="Rehearsal" subtitle="Studio 3" group="band" groupName="The Wanderers" />
</ListGroup>
```
- `highlight` fills the day tile for the soonest date.
  `group={null}` inside a single group's Schedule.
