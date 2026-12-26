A settings-style row inside ListGroup.
```jsx
<ListRow icon="calendar" title="Add my services to Calendar" accessory={<Switch checked />} />
<ListRow title="Delete my account" destructive />
```
- Icon tile colours: accent for app features, var(--dawn-500) for notifications, var(--sky-500) for calendar, var(--linen-500) for system.
- Sign-in rows (Settings, Sign-ins; issue #1269): a row about an Apple or a Google sign-in starts with that company's own mark on a 30px tile, corner 8, in place of an icon tile, whether the sign-in is linked or not. The words start at 58px, as beside an icon tile.
  - Apple: the logo alone, 14px, white on black; in dark mode black on white. No other colour.
  - Google: the standard colour G, 15px, on #FFFFFF with a 1px #747775 edge; in dark mode on #131314 with a 1px #8E918F edge. Never one colour, and never straight on the card, whose dark colour is not one Google allows behind the G.
  - Both tiles are the same size, so neither company leads. VoiceOver reads the row's words only.
