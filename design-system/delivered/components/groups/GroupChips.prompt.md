Scrolling pick-one chips for Library filters and the Add to chooser.
```jsx
<GroupChips label="Show" options={['All', 'Mine', 'The Wanderers', 'Riverside', 'Songbook']} value={chip} onChange={setChip} />
```
- In a song picker each option but All carries its library's mark: see `SourceFilter`.
