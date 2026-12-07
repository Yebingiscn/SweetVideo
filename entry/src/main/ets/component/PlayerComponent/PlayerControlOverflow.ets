import { uiMaterial } from '@kit.ArkUI'
import { SymbolGlyphFancyModifier } from '../../common/AttributeModifierConfig'
import { MaterialCapability } from '../../common/MaterialCapability'
import { PlayerControlId } from '../../utils/PlayerControlsLayout'
import { playerControlLabel } from './PlayerControlPresentation'

@Builder
export function PlayerControlGlyph(icon: Resource, inOverflow: boolean) {
  SymbolGlyph(icon)
    .attributeModifier(new SymbolGlyphFancyModifier(23, '', ''))
    .fontColor([inOverflow ? $r('app.color.text_color') : '#f0f0f0'])
    .opacity(inOverflow ? 1 : 0.8)
}

@Builder
export function PlayerControlButtonIcon(icon: Resource, id: PlayerControlId, inOverflow: boolean) {
  if (inOverflow) {
    Row({ space: 12 }) {
      PlayerControlGlyph(icon, true)
      Text(playerControlLabel(id))
        .fontSize(16)
        .fontColor($r('app.color.text_color'))
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: 10, right: 10 })
  } else {
    PlayerControlGlyph(icon, false)
  }
}

@Builder
export function PlayerControlOverflowValue(id: PlayerControlId, value: ResourceStr | undefined) {
  Row({ space: 12 }) {
    Text(playerControlLabel(id))
      .layoutWeight(1)
      .fontSize(16)
      .fontColor($r('app.color.text_color'))
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
    Text(value)
      .fontSize(14)
      .fontColor($r('sys.color.font_secondary'))
      .maxLines(1)
  }
  .width('100%')
  .padding({ left: 10, right: 10 })
}

export function playerControlOverflowOptions(onWillAppear: () => void, onDisappear: () => void,
  onAppear?: () => void): SheetOptions {
  return {
    height: SheetSize.FIT_CONTENT,
    preferType: SheetType.CENTER,
    enableOutsideInteractive: false,
    dragBar: false,
    showClose: true,
    title: { title: $r('app.string.player_controls_more') },
    onWillAppear: onWillAppear,
    onAppear: onAppear,
    onDisappear: onDisappear,
    systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.THICK
    }) : undefined
  }
}

export class PlayerControlOverflowOverlays {
  private names: Set<string> = new Set<string>()

  update(name: string, open: boolean, notify: (name: string, open: boolean) => void): void {
    if (open) {
      if (this.names.has(name)) {
        return
      }
      this.names.add(name)
    } else if (!this.names.delete(name)) {
      return
    }
    notify(name, open)
  }

  clear(notify: (name: string, open: boolean) => void): void {
    this.names.forEach((name: string) => notify(name, false))
    this.names.clear()
  }
}
