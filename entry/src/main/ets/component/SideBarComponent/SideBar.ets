import HomeSidebarLayout from '../../utils/HomeSidebarLayout'

@ObservedV2
export class SideBarController {
  @Trace mode: SideBarContainerType = SideBarContainerType.Embed
  @Trace visibility: Visibility = Visibility.Hidden
  @Trace overlay: boolean = false
  @Trace isShow: boolean = false
  private closeTimer: number | undefined = undefined

  @Computed
  get contentScale(): number {
    return this.isShow && this.mode === SideBarContainerType.Overlay ? HomeSidebarLayout.overlayContentScale : 1
  }

  public open() {
    this.clearCloseTimer()
    this.visibility = Visibility.Visible
    this.isShow = true
    this.overlay = this.mode === SideBarContainerType.Overlay
  }

  public close(isPlayAnimation: boolean) {
    this.clearCloseTimer()
    this.visibility = Visibility.Hidden
    this.overlay = false
    if (this.mode === SideBarContainerType.Overlay && isPlayAnimation) {
      this.closeTimer = setTimeout(() => {
        this.closeTimer = undefined
        this.isShow = false
      }, 200)
    } else {
      this.isShow = false
    }
  }

  public closeIfOverlay(isPlayAnimation: boolean) {
    if (this.mode === SideBarContainerType.Overlay) {
      this.close(isPlayAnimation)
    }
  }

  private clearCloseTimer(): void {
    if (this.closeTimer !== undefined) {
      clearTimeout(this.closeTimer)
      this.closeTimer = undefined
    }
  }
}
