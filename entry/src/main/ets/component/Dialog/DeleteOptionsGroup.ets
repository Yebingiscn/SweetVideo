import { DeleteType } from '../../common/enum/DeleteType'
import { DANGER_COLOR, DANGER_COLOR_ALPHA_15, WARNING_COLOR, WARNING_COLOR_ALPHA_15 } from '../../common/Constants'
import { ButtonFancyModifier } from '../../common/AttributeModifierConfig'

type DeleteOption = 'soft' | 'hard' | 'recent'

interface DeleteOptionsParams {
  deleteOption: DeleteOption
  permanentDeleteVisibility: boolean
  moveToRecentVisibility: boolean
  onOptionChange: (_option: DeleteOption) => void
  onConfirm: (_deleteType: DeleteType) => void
  onCancel: () => void
}

@Builder
export function DeleteOptionsBuilder($$: DeleteOptionsParams) {
  Column({ space: 12 }) {
    Row() {
      Radio({ value: 'soft', group: 'deleteOptionsGroup' })
        .radioStyle({
          checkedBackgroundColor: $r('app.color.main_color')
        })
        .checked($$.deleteOption === 'soft')
        .onChange((checked: boolean) => {
          if (checked) {
            $$.onOptionChange('soft')
          }
        })
        .width(20)
        .height(20)
      Column() {
        Text($r('app.string.remove_from_list'))
          .fontSize(15)
          .fontColor($r('app.color.text_color'))
          .fontWeight(FontWeight.Medium)
        Text($r('app.string.remove_from_list_desc'))
          .fontSize(12)
          .fontColor($r('app.color.text_color'))
          .opacity(0.6)
      }
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 8 })
    }
    .width('100%')
    .onClick(() => $$.onOptionChange('soft'))

    if ($$.permanentDeleteVisibility) {
      Row() {
        Radio({ value: 'hard', group: 'deleteOptionsGroup' })
          .radioStyle({
            checkedBackgroundColor: DANGER_COLOR
          })
          .checked($$.deleteOption === 'hard')
          .onChange((checked: boolean) => {
            if (checked) {
              $$.onOptionChange('hard')
            }
          })
          .width(20)
          .height(20)
        Column() {
          Text($r('app.string.delete_file'))
            .fontSize(15)
            .fontColor($$.deleteOption === 'hard' ? DANGER_COLOR : $r('app.color.text_color'))
            .fontWeight(FontWeight.Medium)
          Text($r('app.string.delete_file_desc'))
            .fontSize(12)
            .fontColor(DANGER_COLOR)
            .opacity(0.8)
        }
        .alignItems(HorizontalAlign.Start)
        .margin({ left: 8 })
      }
      .width('100%')
      .onClick(() => $$.onOptionChange('hard'))
    }

    if ($$.moveToRecentVisibility) {
      Row() {
        Radio({ value: 'recent', group: 'deleteOptionsGroup' })
          .radioStyle({
            checkedBackgroundColor: WARNING_COLOR
          })
          .checked($$.deleteOption === 'recent')
          .onChange((checked: boolean) => {
            if (checked) {
              $$.onOptionChange('recent')
            }
          })
          .width(20)
          .height(20)
        Column() {
          Text($r('app.string.move_to_recent_deleted'))
            .fontSize(15)
            .fontColor($$.deleteOption === 'recent' ? WARNING_COLOR : $r('app.color.text_color'))
            .fontWeight(FontWeight.Medium)
          Text($r('app.string.move_to_recent_deleted_desc'))
            .fontSize(12)
            .fontColor(WARNING_COLOR)
            .opacity(0.8)
        }
        .alignItems(HorizontalAlign.Start)
        .margin({ left: 8 })
      }
      .width('100%')
      .onClick(() => $$.onOptionChange('recent'))
    }

    Row({ space: 20 }) {
      Button({ type: ButtonType.Normal, stateEffect: true }) {
        Text($r('app.string.cancel'))
          .fontSize(15)
          .fontColor($r('app.color.text_color'))
          .fontWeight(FontWeight.Medium)
          .padding({ left: 12, right: 12 })
      }
      .attributeModifier(new ButtonFancyModifier('', 36))
      .constraintSize({ minWidth: 76 })
      .backgroundColor($r('sys.color.button_background_color_transparent'))
      .onClick(() => $$.onCancel())

      Button({ type: ButtonType.Normal, stateEffect: true }) {
        Text($r('app.string.sure'))
          .fontSize(15)
          .fontColor(getActionTextColor($$.deleteOption))
          .fontWeight(FontWeight.Medium)
          .padding({ left: 12, right: 12 })
      }
      .attributeModifier(new ButtonFancyModifier('', 36))
      .constraintSize({ minWidth: 76 })
      .backgroundColor(getActionBgColor($$.deleteOption))
      .onClick(() => {
        let deleteType = DeleteType.SOFT
        if ($$.deleteOption === 'hard') {
          deleteType = DeleteType.HARD
        } else if ($$.deleteOption === 'recent') {
          deleteType = DeleteType.RECENT
        }
        $$.onConfirm(deleteType)
      })
    }
    .width('100%')
    .justifyContent(FlexAlign.SpaceEvenly)
    .margin({ bottom: 5 })
  }
  .width('100%')
  .padding({ left: 8, right: 8 })
}

function getActionTextColor(deleteOption: DeleteOption): ResourceColor {
  if (deleteOption === 'hard') {
    return DANGER_COLOR
  }
  if (deleteOption === 'recent') {
    return WARNING_COLOR
  }
  return $r('app.color.text_color')
}

function getActionBgColor(deleteOption: DeleteOption): ResourceColor {
  if (deleteOption === 'hard') {
    return DANGER_COLOR_ALPHA_15
  }
  if (deleteOption === 'recent') {
    return WARNING_COLOR_ALPHA_15
  }
  return $r('sys.color.button_background_color_transparent')
}
