; extends

((comment) @_language
  . (indented_string_expression) @embedded
  (#lua-match? @_language "^/%*%s*[%w_-]+%s*%*/$")
  (#set! priority 99))
