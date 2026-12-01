import { MutableBinding } from '@kit.ArkUI'
import { LightMaterialModifier } from '../../common/AttributeModifierConfig'

interface SearchFieldParams {
  searchValue: MutableBinding<string>
  placeholder?: ResourceStr
  controller?: SearchController
  focusId?: string
  onChange?: () => void
  onSubmit?: (value: string) => void
  onEditChange?: (isEditing: boolean) => void
  onSearchFocus?: () => void
  onSearchBlur?: () => void
}

@Builder
export function SearchFieldBuilder($$: SearchFieldParams) {
  Search({
    controller: $$.controller,
    placeholder: $$.placeholder ?? $r('app.string.search_placeholder'),
    value: $$.searchValue.value
  })
    .id($$.focusId ?? '')
    .layoutWeight(1)
    .height(40)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
    .animation({ duration: 300, curve: Curve.Ease })
    .attributeModifier(new LightMaterialModifier())
    .keyboardAppearance(KeyboardAppearance.IMMERSIVE)// 设置搜索框沉浸模式
    .onChange((value: string) => {
      $$.searchValue.value = value
      $$.onChange?.()
    })
    .onSubmit((value: string) => {
      $$.onSubmit?.(value)
    })
    .onEditChange((isEditing: boolean) => {
      $$.onEditChange?.(isEditing)
    })
    .onFocus(() => {
      $$.onSearchFocus?.()
    })
    .onBlur(() => $$.onSearchBlur?.())
}
