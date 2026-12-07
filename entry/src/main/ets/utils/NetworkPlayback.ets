import StreamHeaders from './StreamHeaders'
import BluRayDirectory from './BluRayDirectory'
import { NetworkBluRay } from './NetworkBluRay'
import SmbUtil, { SmbPlayback } from './SmbUtil'
import WebDavUtil, { WebDavRequest } from './WebDavUtil'
import { VideoMetadata } from '../interfaces/VideoMetadataInterface'
import FtpUtil, { FtpPlayback } from './FtpUtil'
import ToolsUtil from './ToolsUtil'
import IsoFileUtil from './IsoFileUtil'
import { http } from '@kit.NetworkKit'
import { util } from '@kit.ArkTS'
import { closeWebDavImage, openWebDavImage } from 'libmpvnative.so'

/** Credentials belong to a player session, never to persisted media metadata. */
export class NetworkPlayback {
  static async cacheSubtitle(item: VideoMetadata): Promise<void> {
    if (FtpUtil.isFtp(item.uri)) await FtpUtil.cacheSubtitle(item)
    else if (/^webdav:\/\//i.test(item.uri)) await WebDavUtil.cacheSubtitle(item)
    else await SmbUtil.cacheSubtitle(item)
  }

  private disc: NetworkBluRay | undefined = undefined
  private smb: SmbPlayback = new SmbPlayback()
  private ftp: FtpPlayback = new FtpPlayback()
  private source: string = ''
  private url: string = ''
  private authorization: Record<string, string> = {}
  private version: number = 0
  private request: WebDavRequest | undefined = undefined
  private webDavImage: string = ''
  private networkSacd: boolean = false

  async resolve(source: string): Promise<string> {
    if (this.source === source && this.url) return this.url
    this.close()
    if (/^sftp:\/\//i.test(source.trim())) throw new Error(ToolsUtil.getStringResource($r('app.string.sftp_unsupported').id))
    const version = this.version
    const isImage = IsoFileUtil.isNetworkImage(source)
    if (BluRayDirectory.isRemoteEntry(source)) {
      const disc = new NetworkBluRay()
      this.disc = disc
      await disc.prepare(source)
      if (version !== this.version) { disc.close(); throw new Error('Network disc cancelled') }
      this.url = disc.localRoot
    } else if (FtpUtil.isFtp(source)) {
      const url = await this.ftp.resolve(source)
      if (version !== this.version) throw new Error(ToolsUtil.getStringResource($r('app.string.ftp_cancelled').id))
      this.url = url
    } else if (/^webdav:\/\//i.test(source)) {
      const request = new WebDavRequest()
      this.request = request
      try {
        if (isImage) {
          const image = await WebDavUtil.prepareImage(source, request)
          this.checkVersion(version)
          this.webDavImage = openWebDavImage(image.url, image.headers['Authorization'] ?? '', image.size,
            util.generateRandomUUID(true))
          this.url = this.webDavImage
        } else {
          const resolved = await WebDavUtil.prepareSource(source, request)
          this.checkVersion(version)
          this.authorization = resolved.headers
          this.url = resolved.url
        }
      } finally {
        request.close()
        if (this.request === request) this.request = undefined
      }
    } else {
      const url = await this.smb.resolve(source)
      this.checkVersion(version)
      this.url = url
    }
    if (isImage) {
      const sacd = await this.probeSacd(this.url, version)
      this.checkVersion(version)
      this.networkSacd = sacd
    }
    this.source = source
    return this.url
  }

  private checkVersion(version: number): void {
    if (version !== this.version) {
      throw new Error(ToolsUtil.getStringResource($r('app.string.network_playback_cancelled').id))
    }
  }

  private async probeSacd(url: string, version: number): Promise<boolean> {
    const request = new WebDavRequest()
    this.request = request
    try {
      const sacd = await IsoFileUtil.probeRemoteSacd(async (start: number, end: number): Promise<ArrayBuffer> => {
        const response = await request.request(url, {
          method: http.RequestMethod.GET, header: { 'Range': `bytes=${start}-${end}` },
          expectDataType: http.HttpDataType.ARRAY_BUFFER, usingCache: false, maxRedirects: 0,
          connectTimeout: 5000, readTimeout: 15000, maxLimit: end - start + 1
        })
        if (response.responseCode === 416) return new ArrayBuffer(0)
        if (response.responseCode !== 206 || !(response.result instanceof ArrayBuffer)) {
          throw new Error('Network ISO range unavailable')
        }
        return response.result
      })
      return sacd
    } catch (_) {
      this.checkVersion(version)
      this.close()
      throw new Error(ToolsUtil.getStringResource($r('app.string.network_iso_prepare_failed').id))
    } finally {
      request.close()
      if (this.request === request) this.request = undefined
    }
  }

  isNetworkSacd(source: string): boolean {
    return source === this.source && this.networkSacd
  }

  current(source: string): string {
    if (BluRayDirectory.isRemoteEntry(source)) return this.discSession(source).localRoot
    if (FtpUtil.isFtp(source) || /^webdav:\/\//i.test(source)) {
      if (source !== this.source || !this.url) throw new Error(ToolsUtil.getStringResource($r('app.string.network_playback_cancelled').id))
      return this.url
    }
    return this.smb.current(source)
  }

  discSession(source: string): NetworkBluRay {
    if (source !== this.source || !this.disc?.localRoot) throw new Error('Network disc unavailable')
    return this.disc
  }

  headers(original?: Record<string, string>, custom?: Record<string, string>, userAgent?: string): Record<string, string> | undefined {
    if (this.disc) return this.disc.headers
    if (FtpUtil.isFtp(this.source)) return undefined
    return /^webdav:\/\//i.test(this.source) ? this.authorization :
      StreamHeaders.merge(StreamHeaders.merge(userAgent ? { 'user-agent': userAgent } : {}, custom), original)
  }

  close(): void {
    this.version++
    this.disc?.close()
    this.disc = undefined
    this.request?.close()
    this.request = undefined
    this.smb.close()
    this.ftp.close()
    if (this.webDavImage) closeWebDavImage(this.webDavImage)
    this.webDavImage = ''
    this.networkSacd = false
    this.source = ''; this.url = ''; this.authorization = {}
  }
}
