openbugs <- function(
  data, inits, parameters.to.save, model.file = "model.txt",
  n.chains = 3, n.iter = 2000, n.burnin = floor(n.iter / 2),
  n.thin = max(1, floor(n.chains * (n.iter - n.burnin) / n.sims)), n.sims = 1000,
  DIC = TRUE, bugs.directory = "c:/Program Files/OpenBUGS/",
  working.directory = NULL, digits = 5, over.relax = FALSE, seed = NULL
) {
  if (!is.R()) {
    stop("OpenBUGS is not yet available in S-PLUS")
  }
  if (!requireNamespace("BRugs")) {
    stop("BRugs is required")
  }

  ## switching from bugs() to BRugsFit() notation
  modelFile <- model.file # nolint: object_name_linter.
  numChains <- n.chains # nolint: object_name_linter.
  nBurnin <- n.burnin # nolint: object_name_linter.
  nIter <- n.iter - n.burnin # nolint: object_name_linter.
  nThin <- n.thin # nolint: object_name_linter.
  if (DIC) parameters.to.save <- c(parameters.to.save, "deviance")
  parametersToSave <- parameters.to.save # nolint: object_name_linter.

  ## Move to working drirectory or temporary directory when NULL
  inTempDir <- FALSE # nolint: object_name_linter.
  if (is.null(working.directory)) {
    working.directory <- tempdir()
    inTempDir <- TRUE # nolint: object_name_linter.
  }
  savedWD <- getwd() # nolint: object_name_linter.
  setwd(working.directory)
  on.exit(setwd(savedWD))

  if (inTempDir && basename(model.file) == model.file) {
    try(file.copy(file.path(savedWD, model.file), model.file, overwrite = TRUE))
  }
  if (!file.exists(modelFile)) {
    stop(modelFile, " does not exist")
  }
  if (file.info(modelFile)$isdir) {
    stop(modelFile, " is a directory, but a file is required")
  }
  ## kludge to add carriage-returns (line-feeds?) to the model file
  if (!length(grep("\r\n", readChar(modelFile, 10^3)))) {
    message("Carriage returns added to model file ", modelFile)
    model <- readLines(modelFile)
    try(writeLines(model, modelFile))
  }
  BRugs::modelCheck(modelFile)
  if (!(is.vector(data) && is.character(data) && all(file.exists(data)))) {
    data <- BRugs::bugsData(data, digits = digits)
  }
  if (inTempDir && all(basename(data) == data)) {
    try(file.copy(file.path(savedWD, data), data, overwrite = TRUE))
  }
  BRugs::modelData(data)
  BRugs::modelCompile(numChains)
  if (!is.null(seed)) BRugs::modelSetRN(seed)
  if (missing(inits) || is.null(inits)) {
    BRugs::modelGenInits()
  } else {
    inits_need_writing <- is.list(inits) || is.function(inits) ||
      (is.character(inits) && !any(file.exists(inits)))
    if (inits_need_writing) {
      inits <- BRugs::bugsInits(
        inits = inits, numChains = numChains,
        digits = digits
      )
    }
    if (inTempDir && all(basename(inits) == inits)) {
      try(file.copy(file.path(savedWD, inits), inits, overwrite = TRUE))
    }
    BRugs::modelInits(inits)
    BRugs::modelGenInits()
  }
  BRugs::samplesSetThin(nThin)
  ## set the adaptive phases

  ## We do no longer have any Registry.txt file available,
  ## hence not resetting the adaptive phase any more.
  ## People should move to BRugs directly.
  if (getOption("BRugsVerbose")) {
    cat("Sampling has been started ...\n")
    flush.console()
  }
  BRugs::modelUpdate(nBurnin, overRelax = over.relax)
  if (DIC) {
    BRugs::dicSet()
    on.exit(BRugs::dicClear(), add = TRUE)
  }
  BRugs::samplesSet(parametersToSave)
  BRugs::modelUpdate(nIter, overRelax = over.relax)
  params <- sort.name(BRugs::samplesMonitors("*"), parametersToSave)
  samples <- sapply(params, BRugs::samplesSample)
  n.saved.per.chain <- nrow(samples) / numChains
  samples.array <- array(samples, c(n.saved.per.chain, numChains, ncol(samples)))
  dimnames(samples.array)[[3]] <- dimnames(samples)[[2]]
  if (DIC) {
    DICOutput <- BRugs::dicStats() # nolint: object_name_linter.
  } else {
    DICOutput <- NULL # nolint: object_name_linter.
  }
  bugs.output <- as.bugs.array(
    sims.array = samples.array,
    model.file = modelFile, program = "OpenBUGS",
    DIC = DIC, DICOutput = DICOutput,
    n.iter = n.iter, n.burnin = n.burnin, n.thin = n.thin
  )
  bugs.output
}

## sorter called by openbugs() to save the parameters in the specified order
sort.name <- function(a, b) {
  ## sort the scalar parameter names in the vector "a" according to the
  ## ordering of their stems in the shorter vector "b"
  bracket.pos <- regexpr("\\[", a)
  a.stem <- substr(a, 1, ifelse(bracket.pos > 0, bracket.pos - 1, nchar(a)))
  a[order(match(a.stem, b))]
}
