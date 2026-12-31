// Only synchronous SDK errors cross the UTS boundary as return values.
function wrapPermission(invoke) {
  return (permissions, onGranted, onDenied) => {
    const failure = invoke(permissions, onGranted, onDenied);
    if (failure != null) {
      const error = new Error(failure.message);
      error.name = failure.name;
      throw error;
    }
  };
}

export function initCheck(check) {
  return wrapPermission(check);
}

export function initRequest(request) {
  return wrapPermission(request);
}
