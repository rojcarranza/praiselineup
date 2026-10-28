/** iOS search field (sunken, magnifier, clear button). */
export interface SearchFieldProps {
  value?: string;
  onChange?: (value: string) => void;
  placeholder?: string;
}
export function SearchField(props: SearchFieldProps): JSX.Element;
