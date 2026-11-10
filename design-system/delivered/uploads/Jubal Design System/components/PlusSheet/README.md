Plus sheet, screen 34. Positioned inside the screen like any Sheet.
```jsx
<PlusSheet open={plus} onClose={() => setPlus(false)} state={st} onBuy={buy} onRestore={restore} />
```
- States: `idle`, `buying`, `bought`, `restore-none`.
