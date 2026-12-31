interface PermissionResult {
  permission: string;
  granted: boolean;
  reason: string;
}

export interface AndroidPermissionReason extends PermissionResult {
  doNotAskAgain: boolean;
  skipRequest: boolean | null;
}

export interface IOSPermissionReason extends PermissionResult {
  authorizationStatus: string;
  accuracyAuthorization: string;
}

export type PermissionReason = AndroidPermissionReason | IOSPermissionReason;
export type PermissionCallback = (reasons: PermissionReason[]) => void;

export type PermissionOperation = (
  permissions: string[],
  onGranted: PermissionCallback,
  onDenied: PermissionCallback
) => void;

/**
 * 检查 LOCATION.COARSE.WHEN_IN_USE 和 LOCATION.FINE.WHEN_IN_USE。
 * Android 还支持 LOCATION.COARSE.ALWAYS 和 LOCATION.FINE.ALWAYS。
 * iOS 不支持 ALWAYS。不支持的名称会同步抛错。
 */
export declare const check: PermissionOperation;

/**
 * 仅申请 LOCATION.COARSE.WHEN_IN_USE 和 LOCATION.FINE.WHEN_IN_USE。
 * 传入 ALWAYS 时，Android 回调 onDenied (INVALID_REQUEST)，iOS 同步抛错。
 * 其他不支持的名称会同步抛错。
 */
export declare const request: PermissionOperation;
