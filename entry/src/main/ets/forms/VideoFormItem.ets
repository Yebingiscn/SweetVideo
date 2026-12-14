// The provider passes FormDimension values to the card through LocalStorage.
export enum VideoFormDimension {
  Compact = 1,
  Square = 2,
  Wide = 3,
  Large = 4
}

export class VideoFormItem {
  mediaId: string = ''
  title: string = ''
  cover: string = ''
}
